import SwiftUI

/// Presentation controls for configuring edge-wrap delay and hold-to-cancel behavior.
struct EdgeWrapSettingsControls: View {
    @Binding var wrapDelayMilliseconds: Int
    @Binding var holdToCancelEnabled: Bool
    @Binding var holdDurationMilliseconds: Int

    var body: some View {
        roundedMillisecondsRow(
            "Edge-wrap delay",
            value: $wrapDelayMilliseconds,
            in: 0...700,
            step: 10
        )

        Toggle(isOn: $holdToCancelEnabled) {
            Text("Hold at edge to cancel")
            Text("Holding the black edge cancels wrap-around.")
        }

        if holdToCancelEnabled {
            roundedMillisecondsRow(
                "Hold duration",
                value: $holdDurationMilliseconds,
                in: 200...800,
                step: 50
            )
        }
    }

    private func roundedMillisecondsRow(
        _ title: String,
        value: Binding<Int>,
        in range: ClosedRange<Double>,
        step: Double
    ) -> some View {
        LabeledContent {
            HStack {
                // No `step`: it draws a tick per step. The value is rounded instead.
                Slider(
                    value: Binding(
                        get: { Double(value.wrappedValue) },
                        set: { value.wrappedValue = Int(($0 / step).rounded()) * Int(step) }
                    ),
                    in: range
                )
                .frame(width: 160)
                Text("\(value.wrappedValue) ms")
                    .monospacedDigit()
                    .frame(width: 56, alignment: .trailing)
            }
        } label: {
            Text(title)
        }
    }
}

#Preview {
    @Previewable @State var wrapDelayMilliseconds = 500
    @Previewable @State var holdToCancelEnabled = true
    @Previewable @State var holdDurationMilliseconds = 350

    Form {
        EdgeWrapSettingsControls(
            wrapDelayMilliseconds: $wrapDelayMilliseconds,
            holdToCancelEnabled: $holdToCancelEnabled,
            holdDurationMilliseconds: $holdDurationMilliseconds
        )
    }
    .formStyle(.grouped)
    .frame(width: 480)
}
