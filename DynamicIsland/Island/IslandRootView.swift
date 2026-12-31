import SwiftUI

struct IslandRootView: View {
    let model: IslandModel
    let music: MusicController
    let timers: TimerController

    var body: some View {
        ZStack {
            // With Reduce Motion each layout is a new view, so SwiftUI fades between them instead of morphing.
            IslandBody(model: model, music: music, timers: timers, state: model.state, layout: model.layout)
                .id(model.reduceMotion ? AnyHashable(model.layout) : AnyHashable("island"))
                .transition(.opacity)
        }
        .frame(width: IslandMetrics.canvas.width, height: IslandMetrics.canvas.height)
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
    }
}

private struct IslandBody: View {
    let model: IslandModel
    let music: MusicController
    let timers: TimerController
    let state: IslandState
    let layout: IslandLayout

    var body: some View {
        let presentation = state.presentation
        ZStack {
            IslandSilhouette(layout: layout)
                .foregroundStyle(model.highlightShape ? Color.red : Color.black)

            ZStack {
                ForEach(state.visibleActivities) { activity in
                    let slot = ActivitySlot(activity.id, in: presentation)
                    ActivityView(model: model, music: music, activity: activity,
                                 place: ActivityPlace(slot: slot, metrics: model.metrics, layout: layout))
                        .modifier(SwipeFollow(model: model, isTarget: isSwiped(activity.id, slot)))
                        .transition(contentTransition)
                }
                if case .alert(let alert, _) = presentation {
                    AlertView(model: model, alert: alert, layout: layout)
                        .modifier(SwipeFollow(model: model, isTarget: model.swipeTarget == .body))
                        .id(alert.slot)
                        .transition(contentTransition)
                }
                if case .timerPicker = presentation {
                    TimerPickerView(model: model, timers: timers, layout: layout)
                        .modifier(SwipeFollow(model: model, isTarget: true))
                }
                if let accessory {
                    AccessoryRow(model: model, alert: accessory, layout: layout)
                        .id(accessory.slot)
                        .transition(detailTransition(model))
                }
            }
            .mask { IslandSilhouette(layout: layout) }
        }
    }

    private var accessory: IslandAlert? {
        switch state.presentation {
        case .expanded(_, let accessory), .alert(_, let accessory), .timerPicker(let accessory): accessory
        default: nil
        }
    }

    private func isSwiped(_ id: String, _ slot: ActivitySlot) -> Bool {
        switch model.swipeTarget {
        case .bubble(let target): target == id
        case .body: slot == .compact || slot == .attached || slot == .expanded
        }
    }

    private var contentTransition: AnyTransition {
        if model.reduceMotion { return .opacity }
        let scale = AnyTransition.scale(scale: 0.8, anchor: UnitPoint(x: 0.5, y: 0.08))
        return .asymmetric(
            insertion: .opacity.combined(with: scale).animation(model.paced(.easeOut(duration: 0.25).delay(0.1))),
            removal: .opacity.combined(with: scale).animation(model.paced(.easeOut(duration: 0.14))))
    }
}

private struct SwipeFollow: ViewModifier {
    let model: IslandModel
    let isTarget: Bool

    func body(content: Content) -> some View {
        let offset = isTarget ? model.swipeOffset : 0
        content.offset(x: offset).opacity(1 - min(abs(offset) / 60, 0.8))
    }
}
