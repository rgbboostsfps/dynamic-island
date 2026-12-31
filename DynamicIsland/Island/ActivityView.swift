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

/// A slot turned into positions on screen.
struct ActivityPlace {
    let slot: ActivitySlot
    let metrics: IslandMetrics
    let layout: IslandLayout

    private var centerX: CGFloat { metrics.centerX }
    private var half: CGFloat { metrics.notch.width / 2 }
    /// Middle of the area beside the camera, nudged towards it.
    private var sideCenter: CGFloat { half + IslandMetrics.compactSide / 2 - 3 }

    /// `expanded` is measured from the island's top left corner.
    func icon(expanded: CGPoint) -> CGPoint {
        let y = layout.stripMiddle
        return switch slot {
        case .compact: CGPoint(x: centerX - sideCenter, y: y)
        case .attached: CGPoint(x: centerX - half - IslandMetrics.attachedSide / 2 + 1, y: y)
        case .bubble(let index): CGPoint(x: centerX + layout.bubbles.centerX(index), y: y)
        case .expanded: CGPoint(x: centerX - layout.outline.leading + expanded.x, y: expanded.y)
        case .stowed: CGPoint(x: centerX, y: y)
        }
    }

    /// `expanded` is measured from the island's top right corner.
    func trailing(expanded: CGPoint = .zero) -> CGPoint {
        slot == .expanded ? CGPoint(x: centerX + layout.outline.trailing - expanded.x, y: expanded.y)
                          : CGPoint(x: centerX + sideCenter, y: layout.stripMiddle)
    }
}

/// All layouts of one activity.
struct ActivityView: View {
    let model: IslandModel
    let music: MusicController
    let activity: IslandActivity
    let place: ActivityPlace

    var body: some View {
        ZStack {
            switch activity.content {
            case .music(let playback):
                MusicActivityView(model: model, music: music, id: activity.id, playback: playback, place: place)
            case .timer(let countdown):
                TimerActivityView(model: model, id: activity.id, countdown: countdown, place: place)
            }
        }
        .foregroundStyle(.white)
        .opacity(place.slot == .stowed ? 0 : 1)
        .allowsHitTesting(place.slot == .expanded)
        .accessibilityHidden(place.slot == .stowed)
    }
}

// MARK: - Shared pieces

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
    func two(_ value: Int) -> String { (value < 10 ? "0" : "") + "\(value)" }
    let hours = total / 3600, minutes = total / 60 % 60
    return hours > 0 ? "\(hours):\(two(minutes)):\(two(total % 60))" : "\(minutes):\(two(total % 60))"
}

struct IconButton: View {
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
