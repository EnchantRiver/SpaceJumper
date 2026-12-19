import SwiftUI

/// Presentation controls for configuring edge-wrap mode, delay, and hold-to-cancel behavior.
struct EdgeWrapSettingsControls: View {
    var showsSkipEdgeBounceOption: Bool = true
    @Binding var skipEdgeBounce: Bool
    var showsWrapDelay: Bool = true
    @Binding var wrapDelayMilliseconds: Int
    @Binding var holdToCancelEnabled: Bool
    @Binding var holdDurationMilliseconds: Int
    var onRestoreDefaults: () -> Void = {}

    var body: some View {
        if showsSkipEdgeBounceOption {
            Toggle(isOn: $skipEdgeBounce) {
                Text("Skip edge bounce (faster)")
                Text("Intercepts desktop swipes directly for instant response. Disables black-edge hold-to-cancel and falls back to macOS swipes near full-screen apps.")
            }
        }

        if !(showsSkipEdgeBounceOption && skipEdgeBounce) {
            if showsWrapDelay {
                roundedMillisecondsRow(
                    "Edge-wrap delay",
                    subtitle: "Minimum wait after an edge swipe (Auto waits only for macOS's bounce animation to finish).",
                    value: $wrapDelayMilliseconds,
                    in: 0...700,
                    step: 10,
                    zeroLabel: "Auto"
                )
            }

            Toggle(isOn: $holdToCancelEnabled) {
                Text("Hold at edge to cancel")
                Text("Holding the black edge cancels wrap-around.")
            }

            if holdToCancelEnabled {
                roundedMillisecondsRow(
                    "Hold duration",
                    subtitle: "How long to hold the black edge before cancelling (default: 350 ms).",
                    value: $holdDurationMilliseconds,
                    in: 200...800,
                    step: 50
                )
            }
        }

        LabeledContent {
            Button("Restore Defaults") { onRestoreDefaults() }
        } label: {
            Text("Edge-wrap defaults")
            Text("Reset edge-wrap mode, delay (Auto), and hold-to-cancel (On, 350 ms) to defaults.")
        }
    }

    private func roundedMillisecondsRow(
        _ title: String,
        subtitle: String,
        value: Binding<Int>,
        in range: ClosedRange<Double>,
        step: Double,
        zeroLabel: String? = nil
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
                Text(value.wrappedValue == 0 ? (zeroLabel ?? "0 ms") : "\(value.wrappedValue) ms")
                    .monospacedDigit()
                    .frame(width: 56, alignment: .trailing)
            }
        } label: {
            Text(title)
            Text(subtitle)
        }
    }
}

#Preview {
    @Previewable @State var skipEdgeBounce = false
    @Previewable @State var wrapDelayMilliseconds = 0
    @Previewable @State var holdToCancelEnabled = true
    @Previewable @State var holdDurationMilliseconds = 350

    Form {
        EdgeWrapSettingsControls(
            skipEdgeBounce: $skipEdgeBounce,
            wrapDelayMilliseconds: $wrapDelayMilliseconds,
            holdToCancelEnabled: $holdToCancelEnabled,
            holdDurationMilliseconds: $holdDurationMilliseconds,
            onRestoreDefaults: {}
        )
    }
    .formStyle(.grouped)
    .frame(width: 480)
}
