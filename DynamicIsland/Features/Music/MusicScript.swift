import AppKit

nonisolated enum MusicError: Error {
    case notRunning
    /// The user declined the Automation prompt.
    case notPermitted
    case failed(Int)
}

/// Talks to the Music app with Apple events, always off the main thread and never launching Music.
/// The codes come from Music's own scripting definition.
actor MusicScript {
    static let bundleID = "com.apple.Music"

    enum Command: String {
        case playPause = "PlPs", next = "Next"
        /// Goes to the start of the track, or to the previous one when already at the start.
        case back = "Back"
    }

    /// Apple events block while waiting for an answer, so they get a thread of their own.
    private let queue = DispatchSerialQueue(label: "music-script")
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    /// Nil when Music is stopped.
    func playback() throws -> MusicPlayback? {
        let target = try target()
        let state = try get(property("pPlS"), from: target).enumCodeValue
        guard state != code("kPSS") else { return nil }

        let position = try get(property("pPos"), from: target).doubleValue
        let measuredAt = Date.now
        let track = property("pTrk")
        func text(_ name: String) -> String { (try? get(property(name, of: track), from: target).stringValue) ?? "" }
        let duration = (try? get(property("pDur", of: track), from: target).doubleValue) ?? 0
        let info = MusicTrack(title: text("pnam"), artist: text("pArt"), album: text("pAlb"),
                              duration: duration.isFinite ? max(duration, 0) : 0)
        guard !info.title.isEmpty else { return nil }
        return MusicPlayback(track: info, isPlaying: state != code("kPSp"),
                             position: position.isFinite ? position : 0, measuredAt: measuredAt)
    }

    /// Nil when Music has no picture for the track, which happens with some streamed music.
    func artwork() throws -> Artwork? {
        let target = try target()
        let first = specifier(want: "cArt", form: "indx", value: NSAppleEventDescriptor(int32: 1), in: property("pTrk"))
        for name in ["pRaw", "pPCT"] {
            if let data = try? get(property(name, of: first), from: target).data, let art = Artwork(data: data) {
                return art
            }
        }
        return nil
    }

    func send(_ command: Command) throws {
        let event = NSAppleEventDescriptor(eventClass: code("hook"), eventID: code(command.rawValue),
                                           targetDescriptor: try target(), returnID: -1, transactionID: 0)
        _ = try reply(to: event)
    }

    func seek(to seconds: TimeInterval) throws {
        let event = NSAppleEventDescriptor(eventClass: code("core"), eventID: code("setd"),
                                           targetDescriptor: try target(), returnID: -1, transactionID: 0)
        event.setParam(property("pPos"), forKeyword: code("----"))
        event.setParam(NSAppleEventDescriptor(double: seconds), forKeyword: code("data"))
        _ = try reply(to: event)
    }

    // MARK: Apple events

    /// Addressing the running process, not the app's name, means an event can never launch Music.
    /// The first call shows the Automation prompt and waits for the answer.
    private func target() throws -> NSAppleEventDescriptor {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).first,
              !app.isTerminated else { throw MusicError.notRunning }
        let target = NSAppleEventDescriptor(processIdentifier: app.processIdentifier)
        guard let address = target.aeDesc else { throw MusicError.notRunning }
        let any = code("****")
        switch Int(AEDeterminePermissionToAutomateTarget(address, any, any, true)) {
        case Int(noErr): return target
        case errAEEventNotPermitted: throw MusicError.notPermitted
        case procNotFound: throw MusicError.notRunning
        case let status: throw MusicError.failed(status)
        }
    }

    private func get(_ object: NSAppleEventDescriptor, from target: NSAppleEventDescriptor) throws -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(eventClass: code("core"), eventID: code("getd"),
                                           targetDescriptor: target, returnID: -1, transactionID: 0)
        event.setParam(object, forKeyword: code("----"))
        guard let result = try reply(to: event).paramDescriptor(forKeyword: code("----")) else { throw MusicError.failed(0) }
        return result
    }

    private func reply(to event: NSAppleEventDescriptor) throws -> NSAppleEventDescriptor {
        let reply: NSAppleEventDescriptor
        do {
            reply = try event.sendEvent(options: [.waitForReply, .neverInteract], timeout: 5)
        } catch {
            let status = (error as NSError).code
            throw status == errAEEventNotPermitted ? MusicError.notPermitted : MusicError.failed(status)
        }
        if let status = reply.paramDescriptor(forKeyword: code("errn"))?.int32Value, status != 0 {
            throw MusicError.failed(Int(status))
        }
        return reply
    }
}

private nonisolated func code(_ text: String) -> FourCharCode {
    text.utf8.reduce(0) { $0 << 8 + FourCharCode($1) }
}

nonisolated func property(_ name: String, of container: NSAppleEventDescriptor = .null()) -> NSAppleEventDescriptor {
    specifier(want: "prop", form: "prop", value: NSAppleEventDescriptor(typeCode: code(name)), in: container)
}

/// "The thing called this, inside that", in the form Apple events expect.
nonisolated func specifier(want: String, form: String, value: NSAppleEventDescriptor,
                           in container: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
    let record = NSAppleEventDescriptor.record()
    record.setDescriptor(NSAppleEventDescriptor(typeCode: code(want)), forKeyword: code("want"))
    record.setDescriptor(NSAppleEventDescriptor(enumCode: code(form)), forKeyword: code("form"))
    record.setDescriptor(value, forKeyword: code("seld"))
    record.setDescriptor(container, forKeyword: code("from"))
    return record.coerce(toDescriptorType: code("obj ")) ?? record
}
