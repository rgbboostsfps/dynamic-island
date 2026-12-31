#if DEBUG
import SwiftUI

/// Debug-only controls for trying the island without real music, chargers or AirPods.
struct SimulatorView: View {
    @Bindable var model: IslandModel
    let timers: TimerController

    var body: some View {
        Form {
            Section("Activities (up to three show at once)") {
                HStack {
                    Button("Sample Track") { 
                        let track = MusicTrack(title: "Sample Track", artist: "Sample Artist", album: "", duration: 214)
                        model.update {
                            $0.start(IslandActivity(id: "sample track", content: .music(
                                MusicPlayback(track: track, isPlaying: true, position: 61))))
                        }
                     }
                    Button("10-Second Timer") { timers.startTimer(seconds: 10) }
                    Button("5-Minute Timer") { timers.startTimer(seconds: 300) }
                }
                HStack {
                    Button("End Newest") { model.update { state in state.activities.first.map { state.end($0.id) } } }
                    Button("End All") { model.update { state in state.activities.forEach { state.end($0.id) } } }
                }
                .disabled(model.state.activities.isEmpty)
            }
            Section("Alerts") {
                HStack {
                    Button("Timer Finished") { fire(.timerFinished) }
                    Button("Low Battery") { fire(.lowBattery(percent: 10)) }
                }
                HStack {
                    Button("Plugged In") { fire(.charging(percent: 64)) }
                    Button("Unplugged") { fire(.unplugged(percent: 64)) }
                }
                HStack {
                    Button("AirPods") { fire(.headphones(name: "Sample AirPods", battery: 85)) }
                    Button("Headphones, No Battery") { fire(.headphones(name: "Sample Headphones", battery: nil)) }
                }
            }
            Section("Testing") {
                Toggle("Slow motion", isOn: $model.slowMotion)
                Toggle("Reduce Motion", isOn: $model.forceReduceMotion)
                Toggle("Color the shape red", isOn: $model.highlightShape)
                Stepper(value: $model.compactExtraHeight, in: -4...6, step: 0.5) {
                    LabeledContent("Bottom edge", value: model.compactExtraHeight, format: .number.precision(.fractionLength(1)))
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 400, height: 600)
    }

    private func fire(_ alert: IslandAlert) { model.update { $0.fire(alert) } }
}
#endif
