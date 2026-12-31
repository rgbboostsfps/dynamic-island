import SwiftUI

/// One running timer in all its sizes.
struct TimerActivityView: View {
    let model: IslandModel
    let id: String
    let countdown: TimerCountdown
    let place: ActivityPlace

    private var slot: ActivitySlot { place.slot }
    private var notch: CGSize { model.metrics.notch }

    var body: some View {
        TimerIcon(countdown: countdown, showsRing: slot.isMinimal)
            .frame(width: slot == .compact ? 18 : 22, height: slot == .compact ? 18 : 22)
            .position(place.icon(expanded: CGPoint(x: 35, y: notch.height / 2 + 4)))

        if slot == .expanded {
            HStack(spacing: 12) {
                CircleButton(symbol: countdown.isPaused ? "play.fill" : "pause.fill",
                             label: countdown.isPaused ? "Resume" : "Pause", tint: .orange) {
                    model.update {
                        $0.change(id, countsAsUse: true) {
                            guard case .timer(var countdown) = $0.content else { return }
                            countdown.togglePause()
                            $0.content = .timer(countdown)
                        }
                    }
                }
                CircleButton(symbol: "xmark", label: "Cancel", tint: .white) {
                    model.update { $0.end(id) }
                }
                Spacer()
                digits(size: 42, weight: .medium)
            }
            .padding(.horizontal, 24)
            .padding(.top, notch.height + 8)
            .modifier(DetailPlacement(model: model, outline: place.layout.outline))
        } else if slot == .compact {
            digits(size: countdown.length >= 3600 ? 11 : 13, weight: .semibold)
                .position(place.trailing())
                .transition(detailTransition(model))
        }
    }

    private func digits(size: CGFloat, weight: Font.Weight) -> some View {
        EverySecond(of: countdown) { remaining in
            // Slightly under, so a tick that comes a moment early does not repeat the last number.
            Text(clock((remaining - 0.05).rounded(.up)))
                .font(.system(size: size, weight: weight, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.orange)
        }
        .fixedSize()
    }
}

/// Redraws on the timer's own seconds, and not at all while it is paused.
private struct EverySecond<Content: View>: View {
    let countdown: TimerCountdown
    let content: (TimeInterval) -> Content

    init(of countdown: TimerCountdown, @ViewBuilder content: @escaping (TimeInterval) -> Content) {
        self.countdown = countdown
        self.content = content
    }

    var body: some View {
        if countdown.isPaused {
            content(countdown.remaining(at: .now))
        } else {
            TimelineView(.periodic(from: countdown.startedAt, by: 1)) { content(countdown.remaining(at: $0.date)) }
        }
    }
}

/// Stopwatch symbol, or a ring of the time left where there is no room for digits.
private struct TimerIcon: View {
    let countdown: TimerCountdown
    let showsRing: Bool

    var body: some View {
        ZStack {
            Image(systemName: "timer")
                .resizable().scaledToFit()
                .fontWeight(.semibold)
                .opacity(showsRing ? 0 : 1)
            if showsRing {
                EverySecond(of: countdown) { remaining in
                    ZStack {
                        Circle().stroke(.orange.opacity(0.3), lineWidth: 3)
                        Circle()
                            .trim(from: 0, to: remaining / countdown.length)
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
