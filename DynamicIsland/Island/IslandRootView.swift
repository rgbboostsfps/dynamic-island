import SwiftUI

struct IslandRootView: View {
    let model: IslandModel

    var body: some View {
        ZStack {
            // With Reduce Motion each layout is a new view, so SwiftUI fades between them instead of morphing.
            IslandBody(model: model, state: model.state, outline: model.outline)
                .id(model.reduceMotion ? AnyHashable(model.outline) : AnyHashable("island"))
                .transition(.opacity)
        }
        .frame(width: IslandMetrics.canvas.width, height: IslandMetrics.canvas.height)
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
    }
}

private struct IslandBody: View {
    let model: IslandModel
    let state: IslandState
    let outline: IslandOutline

    var body: some View {
        ZStack {
            IslandShape(outline: outline)
                .fill(model.highlightShape ? Color.red : Color.black)

            ZStack {
                if let activity = state.visibleActivity {
                    ActivityView(model: model, activity: activity, outline: outline,
                                 isExpanded: state.presentation == .expanded)
                        .id(activity.id)
                        .transition(contentTransition)
                }
            }
            .offset(x: model.swipeOffset)
            .opacity(1 - min(abs(model.swipeOffset) / 60, 0.8))
            .clipShape(IslandShape(outline: outline))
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
