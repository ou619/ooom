import SwiftUI

/// 把系统 Toggle 画成 V6 呼吸开关。读屏仍按系统开关播报。
struct VantaBreathToggleStyle: ToggleStyle {
    /// 只要开关本体的地方传 false。
    var showsLabel = true

    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration, showsLabel: showsLabel)
    }

    private struct Row: View {
        let configuration: ToggleStyleConfiguration
        let showsLabel: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            HStack(spacing: 8) {
                if showsLabel {
                    configuration.label
                    Spacer(minLength: 0)
                }
                VantaBreathSwitch(isOn: configuration.$isOn, label: "")
            }
            .opacity(isEnabled ? 1 : 0.4)
            .accessibilityRepresentation {
                Toggle(isOn: configuration.$isOn) { configuration.label }
                    .toggleStyle(.switch)
            }
        }
    }
}
