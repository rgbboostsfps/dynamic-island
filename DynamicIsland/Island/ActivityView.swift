import SwiftUI

/// Where an activity currently lives. Its icon is the same view in every place, so it travels between them.
enum ActivitySlot: Equatable {
    case compact, attached, bubble(Int), expanded
    /// Out of sight behind the camera while something else has the island.
    case stowed

    init(_ id: String, in presentation: IslandState.Presentation) {
        switch presentation {
        case .compact(id): self = .compact
        case .expanded(id, _): self = .expanded
        case .minimal(id, _): self = .attached
        case .minimal(_, let bubbles):
            self = bubbles.firstIndex(of: id).map { .bubble($0) } ?? .stowed
        default: self = .stowed
        }
    }

    var isMinimal: Bool {
        switch self {
        case .attached, .bubble: true
        default: false
        }
    }
}

/// All layouts of one activity.
struct ActivityView: View {
    let model: IslandModel
    let activity: SampleActivity
    let layout: IslandLayout
    let slot: ActivitySlot

    private var notch: CGSize { model.metrics.notch }
    private var centerX: CGFloat { model.metrics.centerX }
    private var left: CGFloat { centerX - layout.outline.leading }
    private var right: CGFloat { centerX + layout.outline.trailing }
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
        .opacity(slot == .stowed ? 0 : 1)
        .allowsHitTesting(slot == .expanded)
        .accessibilityHidden(slot == .stowed)
    }

    private func iconPosition(expanded: CGPoint) -> CGPoint {
        switch slot {
        case .compact: CGPoint(x: centerX - sideCenter, y: layout.stripMiddle)
        case .attached: CGPoint(x: centerX - notch.width / 2 - IslandMetrics.attachedSide / 2 + 1, y: layout.stripMiddle)
        case .bubble(let index): CGPoint(x: centerX + layout.bubbles.centerX(index), y: layout.stripMiddle)
        case .expanded: expanded
        case .stowed: CGPoint(x: centerX, y: layout.stripMiddle)
        }
    }

    // MARK: Track

    @ViewBuilder private var track: some View {
        SampleArtwork(size: slot == .expanded ? 54 : slot.isMinimal ? 22 : 24, isRound: slot.isMinimal)
            .position(iconPosition(expanded: CGPoint(x: left + 47, y: 44)))

        if slot == .compact || slot == .expanded {
            SoundBars(isPlaying: !activity.isPaused)
                .frame(width: 20, height: 16)
                .position(slot == .expanded ? CGPoint(x: right - 32, y: notch.height / 2 + 4)
                                            : CGPoint(x: centerX + sideCenter, y: layout.stripMiddle))
                .transition(detailTransition(model))
        }

        if slot == .expanded {
            VStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Sample Track").font(.system(size: 14, weight: .semibold))
                    Text("Sample Artist").font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 66)

                TimelineView(.periodic(from: .now, by: 1)) { context in
                    TrackProgress(elapsed: activity.elapsed(at: context.date), length: activity.length)
                }

                HStack(spacing: 34) {
                    IconButton(symbol: "backward.fill", label: "Previous", size: 17) {
                        model.update { $0.restart(activity.id) }
                    }
                    IconButton(symbol: activity.isPaused ? "play.fill" : "pause.fill",
                               label: activity.isPaused ? "Play" : "Pause", size: 23) {
                        model.update { $0.togglePause(activity.id) }
                    }
                    IconButton(symbol: "forward.fill", label: "Next", size: 17) {
                        model.update { $0.restart(activity.id) }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, notch.height + 2)
            .modifier(DetailPlacement(model: model, outline: layout.outline))
        }
    }

    // MARK: Timer

    @ViewBuilder private var timer: some View {
        TimerIcon(activity: activity, showsRing: slot.isMinimal)
            .frame(width: slot == .compact ? 18 : 22, height: slot == .compact ? 18 : 22)
            .position(iconPosition(expanded: CGPoint(x: left + 35, y: notch.height / 2 + 4)))

        if slot == .expanded {
            HStack(spacing: 12) {
                CircleButton(symbol: activity.isPaused ? "play.fill" : "pause.fill",
                             label: activity.isPaused ? "Resume" : "Pause", tint: .orange) {
                    model.update { $0.togglePause(activity.id) }
                }
                CircleButton(symbol: "xmark", label: "Cancel", tint: .white) {
                    model.update { $0.end(activity.id) }
                }
                Spacer()
                countdown(size: 42, weight: .medium)
            }
            .padding(.horizontal, 24)
            .padding(.top, notch.height + 8)
            .modifier(DetailPlacement(model: model, outline: layout.outline))
        } else if slot == .compact {
            countdown(size: 13, weight: .semibold)
                .position(x: centerX + sideCenter, y: layout.stripMiddle)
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
struct DetailPlacement: ViewModifier {
    let model: IslandModel
    let outline: IslandOutline

    func body(content: Content) -> some View {
        content
            .frame(width: outline.width, height: outline.height, alignment: .top)
            .position(x: model.metrics.centerX + (outline.trailing - outline.leading) / 2, y: outline.height / 2)
            .transition(detailTransition(model))
    }
}

func detailTransition(_ model: IslandModel) -> AnyTransition {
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
    let isRound: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: size * (isRound ? 0.5 : 0.22), style: .continuous)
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

/// Stopwatch symbol, or a ring of the time left where there is no room for digits.
private struct TimerIcon: View {
    let activity: SampleActivity
    let showsRing: Bool

    var body: some View {
        ZStack {
            Image(systemName: "timer")
                .resizable().scaledToFit()
                .fontWeight(.semibold)
                .opacity(showsRing ? 0 : 1)
            if showsRing {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    ZStack {
                        Circle().stroke(.orange.opacity(0.3), lineWidth: 3)
                        Circle()
                            .trim(from: 0, to: activity.remaining(at: context.date) / activity.length)
                            .stroke(.orange, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .padding(2)
                }
                .transition(.opacity)
            }
        }
        .foregroundStyle(.orange)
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

struct CircleButton: View {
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
