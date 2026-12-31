import CoreGraphics
import Foundation
import XCTest
@testable import DynamicIsland

final class MusicTests: XCTestCase {
    private let t0 = Date(timeIntervalSinceReferenceDate: 0)
    private let track = MusicTrack(title: "T", artist: "A", album: "B", duration: 100)

    func testPositionRunsWhilePlayingAndStopsAtTheEnd() {
        let playback = MusicPlayback(track: track, isPlaying: true, position: 10, measuredAt: t0)
        XCTAssertEqual(playback.elapsed(at: t0 + 5), 15)
        XCTAssertEqual(playback.elapsed(at: t0 + 500), 100)
    }

    func testPauseResumeAndSeek() {
        var playback = MusicPlayback(track: track, isPlaying: true, position: 10, measuredAt: t0)
        playback.setPlaying(false, now: t0 + 5)
        XCTAssertEqual(playback.elapsed(at: t0 + 60), 15)
        playback.seek(to: 40, now: t0 + 60)
        XCTAssertEqual(playback.elapsed(at: t0 + 90), 40)
        playback.setPlaying(true, now: t0 + 90)
        XCTAssertEqual(playback.elapsed(at: t0 + 92), 42)
    }

    func testRadioWithoutLengthKeepsCounting() {
        let radio = MusicTrack(title: "R", artist: "", album: "", duration: 0)
        XCTAssertEqual(MusicPlayback(track: radio, isPlaying: true, position: 0, measuredAt: t0).elapsed(at: t0 + 7200), 7200)
    }

    func testOnlyRealDifferencesCauseAnUpdate() {
        let shown = MusicPlayback(track: track, isPlaying: true, position: 10, measuredAt: t0)
        let now = t0 + 20
        XCTAssertTrue(shown.agrees(with: MusicPlayback(track: track, isPlaying: true, position: 30.3, measuredAt: now), at: now))
        XCTAssertFalse(shown.agrees(with: MusicPlayback(track: track, isPlaying: true, position: 60, measuredAt: now), at: now))
        XCTAssertFalse(shown.agrees(with: MusicPlayback(track: track, isPlaying: false, position: 30, measuredAt: now), at: now))
    }

    func testAccentColorComesFromThePicture() throws {
        func picture(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) throws -> CGImage {
            let context = try XCTUnwrap(CGContext(data: nil, width: 40, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
                                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.setFillColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
            context.setFillColor(red: r, green: g, blue: b, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 15))
            return try XCTUnwrap(context.makeImage())
        }
        XCTAssertEqual(Artwork.tint(of: try picture(0, 0, 1)).hue, 0.667, accuracy: 0.02)
        XCTAssertEqual(Artwork.tint(of: try picture(0, 0.6, 0)).hue, 0.333, accuracy: 0.02)
        XCTAssertEqual(Artwork.tint(of: try picture(0.8, 0.8, 0.8)), .neutral)
    }

    func testRequestsAreWellFormed() {
        XCTAssertEqual(property("pPos").descriptorType, 0x6F626A20) // 'obj '
        let art = specifier(want: "cArt", form: "indx", value: .init(int32: 1), in: property("pTrk"))
        XCTAssertEqual(property("pRaw", of: art).descriptorType, 0x6F626A20)
    }
}
