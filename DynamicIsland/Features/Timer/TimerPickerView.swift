import SwiftUI

/// Opens when the empty notch is clicked. Uses buttons only, because the island never takes keyboard focus.
struct TimerPickerView: View {
    let model: IslandModel
    let timers: TimerController
    let layout: IslandLayout
    @AppStorage("customTimerMinutes") private var customMinutes = 15

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                ForEach(TimerController.presets, id: \.self) { minutes in
                    Button { timers.startTimer(seconds: Double(minutes) * 60) } label: {
                        Text("\(minutes) min")
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(.orange.opacity(0.25), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel("Start \(minutes) minute timer")
                }
            }
            HStack(spacing: 8) {
                stepButton("minus", label: "One minute less", by: -1)
                Text("\(customMinutes) min").monospacedDigit().frame(width: 70)
                stepButton("plus", label: "One minute more", by: 1)
                Spacer()
                Button { timers.startTimer(seconds: Double(customMinutes) * 60) } label: {
                    Text("Start")
                        .frame(width: 84, height: 34)
                        .background(.orange, in: Capsule())
                        .foregroundStyle(.black)
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Start \(customMinutes) minute timer")
            }
        }
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.top, model.metrics.notch.height + 6)
        .modifier(DetailPlacement(model: model, outline: layout.outline))
    }

    private func stepButton(_ symbol: String, label: String, by step: Int) -> some View {
        Button {
            let range = TimerController.customRange
            customMinutes = min(max(customMinutes + step, range.lowerBound), range.upperBound)
        } label: {
            Image(systemName: symbol)
                .frame(width: 34, height: 34)
                .background(.white.opacity(0.18), in: Circle())
        }
        .buttonStyle(PressStyle())
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }
}
