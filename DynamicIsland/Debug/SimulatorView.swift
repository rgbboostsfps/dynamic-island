#if DEBUG
import SwiftUI

/// Debug-only controls for trying the island without real music or timers.
struct SimulatorView: View {
    @Bindable var model: IslandModel

    var body: some View {
        Form {
            Section("Activity") {
                HStack {
                    Button("Sample Track") { model.update { $0.start(SampleActivity(.track)) } }
                    Button("Sample Timer") { model.update { $0.start(SampleActivity(.timer)) } }
                    Button("End") { model.update { $0.end() } }
                        .disabled(model.state.activity == nil)
                }
            }
            Section("Island") {
                HStack {
                    Button("Open") { model.update { $0.open() } }
                    Button("Close") { model.update { $0.close() } }
                    Button("Hide") { model.update { $0.hide() } }
                }
                .disabled(model.state.visibleActivity == nil)
                LabeledContent("Now showing", value: String(describing: model.state.presentation))
            }
            Section("Match the notch") {
                Stepper(value: $model.compactExtraHeight, in: -4...6, step: 0.5) {
                    LabeledContent("Bottom edge", value: model.compactExtraHeight, format: .number.precision(.fractionLength(1)))
                }
            }
            Section("Testing") {
                Toggle("Slow motion", isOn: $model.slowMotion)
                Toggle("Reduce Motion", isOn: $model.forceReduceMotion)
                Toggle("Color the shape red", isOn: $model.highlightShape)
            }
        }
        .formStyle(.grouped)
        .frame(width: 380, height: 460)
    }
}
#endif
