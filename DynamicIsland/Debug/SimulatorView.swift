#if DEBUG
import SwiftUI

/// Debug-only controls for trying the island without real timers, chargers or AirPods.
struct SimulatorView: View {
    @Bindable var model: IslandModel
    @State private var timerCount = 0
    @State private var volume = 0.5
    @State private var brightness = 0.5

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
                    Button("Add Timer") {
                        timerCount += 1
                        let minutes = [5, 1, 10][timerCount % 3]
                        model.update {
                            $0.start(.timer(id: "timer \(timerCount)", length: Double(minutes) * 60))
                        }
                    }
                }
                HStack {
                    Button("End Newest") { model.update { state in state.activities.first.map { state.end($0.id) } } }
                    Button("End All") { model.update { state in state.activities.forEach { state.end($0.id) } } }
                }
                .disabled(model.state.activities.isEmpty)
            }
            Section("Alerts") {
                HStack {
                    Text("Volume")
                    Spacer()
                    Button("−") { changeVolume(-1 / 16) }
                    Button("+") { changeVolume(1 / 16) }
                    Button("Mute") { fire(.volume(level: volume, isMuted: true)) }
                }
                HStack {
                    Text("Brightness")
                    Spacer()
                    Button("−") { changeBrightness(-1 / 16) }
                    Button("+") { changeBrightness(1 / 16) }
                }
                HStack {
                    Button("Timer Finished") { fire(.timerFinished) }
                    Button("Low Battery") { fire(.lowBattery(percent: 10)) }
                    Button("Charging") { fire(.charging(percent: 64)) }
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
        .frame(width: 400, height: 560)
    }

    private func fire(_ alert: IslandAlert) { model.update { $0.fire(alert) } }

    private func changeVolume(_ step: Double) {
        volume = min(max(volume + step, 0), 1)
        fire(.volume(level: volume, isMuted: false))
    }

    private func changeBrightness(_ step: Double) {
        brightness = min(max(brightness + step, 0), 1)
        fire(.brightness(level: brightness))
    }
}
#endif
