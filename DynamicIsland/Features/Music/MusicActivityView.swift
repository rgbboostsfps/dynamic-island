import SwiftUI

/// The music player in all its sizes.
struct MusicActivityView: View {
    let model: IslandModel
    let music: MusicController
    let id: String
    let playback: MusicPlayback
    let place: ActivityPlace

    private var slot: ActivitySlot { place.slot }
    private var notch: CGSize { model.metrics.notch }
    private var artwork: Artwork? { id == MusicController.activityID ? music.artwork : nil }

    var body: some View {
        ArtworkView(artwork: artwork, size: slot == .expanded ? 54 : slot.isMinimal ? 22 : 24, isRound: slot.isMinimal)
            .onTapGesture { music.openMusic() }
            .accessibilityLabel("Open Music")
            .accessibilityAddTraits(.isButton)
            .position(place.icon(expanded: CGPoint(x: 47, y: 44)))

        if slot == .compact || slot == .expanded {
            SoundBars(isPlaying: playback.isPlaying, color: (artwork?.tint ?? .neutral).color)
                .frame(width: 20, height: 16)
                .position(place.trailing(expanded: CGPoint(x: 32, y: notch.height / 2 + 4)))
                .transition(detailTransition(model))
        }

        if slot == .expanded {
            VStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(playback.track.title).font(.system(size: 14, weight: .semibold))
                    Text(playback.track.artist).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                .padding(.leading, 66)

                TrackProgress(playback: playback) { music.seek(id, to: $0) }

                HStack(spacing: 34) {
                    IconButton(symbol: "backward.fill", label: "Previous", size: 17) { music.back(id) }
                    IconButton(symbol: playback.isPlaying ? "pause.fill" : "play.fill",
                               label: playback.isPlaying ? "Pause" : "Play", size: 23) { music.togglePlay(id) }
                    IconButton(symbol: "forward.fill", label: "Next", size: 17) { music.next(id) }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, notch.height + 2)
            .modifier(DetailPlacement(model: model, outline: place.layout.outline))
        }
    }
}

private struct ArtworkView: View {
    let artwork: Artwork?
    let size: CGFloat
    let isRound: Bool

    var body: some View {
        ZStack {
            if let artwork {
                Image(decorative: artwork.image, scale: 2)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .id(ObjectIdentifier(artwork.image))
                    .transition(.opacity)
            } else {
                Rectangle().fill(Color(white: 0.2))
                Image(systemName: "music.note")
                    .resizable().scaledToFit()
                    .fontWeight(.semibold)
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(size * 0.26)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: artwork)
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * (isRound ? 0.5 : 0.22), style: .continuous))
        .contentShape(Rectangle())
    }
}

/// Decorative bars. They do not read real audio.
private struct SoundBars: View {
    let isPlaying: Bool
    let color: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isPlaying)) { context in
            Canvas { canvas, size in
                let time = context.date.timeIntervalSinceReferenceDate
                let bars = 5
                let step = size.width / CGFloat(bars)
                for bar in 0..<bars {
                    let phase = Double(bar) * 1.7
                    let wave = (sin(time * 6.1 + phase) + sin(time * 9.7 + phase * 2.3)) / 4 + 0.5
                    let height = isPlaying ? size.height * (0.25 + 0.75 * wave) : 3
                    let rect = CGRect(x: CGFloat(bar) * step + 0.5, y: (size.height - height) / 2,
                                      width: step - 1.5, height: height)
                    canvas.fill(Path(roundedRect: rect, cornerRadius: rect.width / 2), with: .color(color))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Progress bar that can be dragged. Music only jumps when the drag ends.
private struct TrackProgress: View {
    let playback: MusicPlayback
    let onSeek: (TimeInterval) -> Void
    @State private var dragged: TimeInterval?

    private var length: TimeInterval { playback.track.duration }
    private var labelWidth: CGFloat { length >= 3600 ? 54 : 40 }

    var body: some View {
        if playback.isPlaying {
            // Ticks on the track's own seconds.
            TimelineView(.periodic(from: playback.virtualStart, by: 1)) { row(elapsed: playback.elapsed(at: $0.date)) }
        } else {
            row(elapsed: playback.elapsed(at: .now))
        }
    }

    private func row(elapsed: TimeInterval) -> some View {
        let shown = dragged ?? elapsed
        return HStack(spacing: 8) {
            Text(clock(shown)).frame(width: labelWidth, alignment: .leading)
            if length > 0 {
                bar(fraction: shown / length)
                Text("-" + clock(length - shown)).frame(width: labelWidth, alignment: .trailing)
            } else {
                Spacer()
                Text("Live")
            }
        }
        .font(.system(size: 11, weight: .medium))
        .monospacedDigit()
        .foregroundStyle(.white.opacity(0.7))
        .frame(height: 14)
    }

    private func bar(fraction: Double) -> some View {
        GeometryReader { proxy in
            Capsule().fill(.white.opacity(0.25))
                .overlay(alignment: .leading) {
                    Rectangle().fill(.white).frame(width: proxy.size.width * min(max(fraction, 0), 1))
                }
                .clipShape(Capsule())
                .frame(height: dragged == nil ? 5 : 8)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle().inset(by: -5))
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { dragged = length * min(max($0.location.x / proxy.size.width, 0), 1) }
                    .onEnded { _ in
                        if let dragged { onSeek(dragged) }
                        dragged = nil
                    })
                .animation(.spring(duration: 0.25), value: dragged == nil)
        }
        .accessibilityLabel("Position")
        .accessibilityValue(clock(length * fraction))
    }
}
