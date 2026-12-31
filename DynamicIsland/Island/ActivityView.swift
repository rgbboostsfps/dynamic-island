import SwiftUI

/// Compact and expanded layouts of one activity.
/// The icon is the same view in both, so it travels to its new place instead of being replaced.
struct ActivityView: View {
    let model: IslandModel
    let activity: SampleActivity
    let outline: IslandOutline
    let isExpanded: Bool

    private var notch: CGSize { model.metrics.notch }
    private var centerX: CGFloat { model.metrics.centerX }
    private var left: CGFloat { centerX - outline.width / 2 }
    private var right: CGFloat { centerX + outline.width / 2 }
    /// Middle of the area beside the camera, nudged towards it.
    private var sideCenter: CGFloat { notch.width / 2 + IslandMetrics.compactSide / 2 - 3 }

    var body: some View {
        ZStack {
            switch activity.kind {
            case .track: track
            case .timer: timer
            }
        }
        .foregroundStyle(.white)
    }

    // MARK: Track

    @ViewBuilder private var track: some View {
        SampleArtwork(size: isExpanded ? 54 : 24)
            .position(isExpanded ? CGPoint(x: left + 47, y: 44)
                                 : CGPoint(x: centerX - sideCenter, y: notch.height / 2))

        SoundBars(isPlaying: !activity.isPaused)
            .frame(width: 20, height: 16)
            .position(isExpanded ? CGPoint(x: right - 32, y: notch.height / 2 + 4)
                                 : CGPoint(x: centerX + sideCenter, y: notch.height / 2))

        if isExpanded {
            VStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Sample Track").font(.system(size: 14, weight: .semibold))
                    Text("Milestone 1").font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 66)

                TimelineView(.periodic(from: .now, by: 1)) { context in
                    TrackProgress(elapsed: activity.elapsed(at: context.date), length: activity.length)
                }

                HStack(spacing: 34) {
                    IconButton(symbol: "backward.fill", label: "Previous", size: 17) {
                        model.update { $0.restartActivity() }
                    }
                    IconButton(symbol: activity.isPaused ? "play.fill" : "pause.fill",
                               label: activity.isPaused ? "Play" : "Pause", size: 23) {
                        model.update { $0.togglePause() }
                    }
                    IconButton(symbol: "forward.fill", label: "Next", size: 17) {
                        model.update { $0.restartActivity() }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, notch.height + 2)
            .modifier(DetailPlacement(model: model, outline: outline))
        }
    }

    // MARK: Timer

    @ViewBuilder private var timer: some View {
        Image(systemName: "timer")
            .resizable().scaledToFit()
            .fontWeight(.semibold)
            .frame(width: isExpanded ? 22 : 18)
            .foregroundStyle(.orange)
            .position(isExpanded ? CGPoint(x: left + 35, y: notch.height / 2 + 4)
                                 : CGPoint(x: centerX - sideCenter, y: notch.height / 2))

        if isExpanded {
            HStack(spacing: 12) {
                CircleButton(symbol: activity.isPaused ? "play.fill" : "pause.fill",
                             label: activity.isPaused ? "Resume" : "Pause", tint: .orange) {
                    model.update { $0.togglePause() }
                }
                CircleButton(symbol: "xmark", label: "Cancel", tint: .white) {
                    model.update { $0.end() }
                }
                Spacer()
                countdown(size: 42, weight: .medium)
            }
            .padding(.horizontal, 24)
            .padding(.top, notch.height + 8)
            .modifier(DetailPlacement(model: model, outline: outline))
        } else {
            countdown(size: 13, weight: .semibold)
                .position(x: centerX + sideCenter, y: notch.height / 2)
                .transition(detailTransition(model))
        }
    }

    private func countdown(size: CGFloat, weight: Font.Weight) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(clock(activity.remaining(at: context.date).rounded(.up)))
                .font(.system(size: size, weight: weight, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.orange)
        }
        .fixedSize()
    }
}

/// Places expanded-only content at the top of the island and fades it in after the shape starts to grow.
private struct DetailPlacement: ViewModifier {
    let model: IslandModel
    let outline: IslandOutline

    func body(content: Content) -> some View {
        content
            .frame(width: outline.width, height: outline.height, alignment: .top)
            .position(x: model.metrics.centerX, y: outline.height / 2)
            .transition(detailTransition(model))
    }
}

private func detailTransition(_ model: IslandModel) -> AnyTransition {
    if model.reduceMotion { return .opacity }
    let base = AnyTransition.opacity.combined(with: .scale(scale: 0.86, anchor: UnitPoint(x: 0.5, y: 0.1)))
    return .asymmetric(insertion: base.animation(model.paced(.easeOut(duration: 0.26).delay(0.12))),
                       removal: base.animation(model.paced(.easeOut(duration: 0.12))))
}

nonisolated func clock(_ seconds: TimeInterval) -> String {
    let total = max(Int(seconds), 0)
    return "\(total / 60):" + (total % 60 < 10 ? "0" : "") + "\(total % 60)"
}

// MARK: - Pieces

private struct SampleArtwork: View {
    let size: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
            .fill(LinearGradient(colors: [.pink, .purple, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                Image(systemName: "music.note")
                    .resizable().scaledToFit()
                    .fontWeight(.semibold)
                    .padding(size * 0.26)
            }
            .frame(width: size, height: size)
    }
}

/// Decorative bars. They do not read real audio.
private struct SoundBars: View {
    let isPlaying: Bool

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
                    canvas.fill(Path(roundedRect: rect, cornerRadius: rect.width / 2), with: .color(.pink))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct TrackProgress: View {
    let elapsed: TimeInterval
    let length: TimeInterval

    var body: some View {
        HStack(spacing: 8) {
            Text(clock(elapsed)).frame(width: 34, alignment: .leading)
            GeometryReader { proxy in
                Capsule().fill(.white.opacity(0.25))
                    .overlay(alignment: .leading) {
                        Capsule().fill(.white).frame(width: proxy.size.width * elapsed / length)
                    }
                    .clipShape(Capsule())
            }
            .frame(height: 5)
            Text("-" + clock(length - elapsed)).frame(width: 34, alignment: .trailing)
        }
        .font(.system(size: 11, weight: .medium))
        .monospacedDigit()
        .foregroundStyle(.white.opacity(0.7))
    }
}

private struct IconButton: View {
    let symbol: String
    let label: String
    let size: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .frame(width: 36, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}

private struct CircleButton: View {
    let symbol: String
    let label: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(tint.opacity(0.25), in: Circle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}

private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}
