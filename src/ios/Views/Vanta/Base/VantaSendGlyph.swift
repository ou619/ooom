import SwiftUI

/// V6 发送键与停止键的外观；点按逻辑仍在 ChatSendButton。
struct VantaSendGlyph: View {
    let halt: Bool
    var enabled: Bool = true

    private static let ink = Color(red: 9.0 / 255, green: 10.0 / 255, blue: 11.0 / 255)

    var body: some View {
        Circle()
            .fill(LinearGradient(stops: stops, startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 34, height: 34)
            .overlay { mark }
            .contentShape(Circle().inset(by: -5))
            .shadow(color: Color.white.opacity(enabled && !halt ? 0.13 : 0), radius: 8, x: 0, y: 1)
    }

    private var stops: [Gradient.Stop] {
        if !enabled {
            return [.init(color: ChatColors.sendButtonDisabled, location: 0),
                    .init(color: ChatColors.sendButtonDisabled, location: 1)]
        }
        if halt {
            return [.init(color: Color.white, location: 0),
                    .init(color: Color(red: 214.0 / 255, green: 216.0 / 255, blue: 218.0 / 255), location: 1)]
        }
        return [.init(color: Color.white, location: 0.06),
                .init(color: Color(red: 211.0 / 255, green: 212.0 / 255, blue: 214.0 / 255), location: 0.57),
                .init(color: Color(red: 167.0 / 255, green: 169.0 / 255, blue: 174.0 / 255), location: 0.95)]
    }

    @ViewBuilder
    private var mark: some View {
        if halt {
            RoundedRectangle(cornerRadius: 2)
                .fill(Self.ink)
                .frame(width: 11, height: 11)
        } else {
            Image(systemName: "arrow.up")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Self.ink)
        }
    }
}
