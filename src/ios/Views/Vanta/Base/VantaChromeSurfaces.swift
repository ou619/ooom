import SwiftUI

/// V6 首页会话头像底座：静态字母纹理加细边，不给每一行挂持续动画。
struct VantaAvatarSurface: View {
    let tint: Color

    var body: some View {
        ZStack {
            Color.black
            Image("VantaCore").resizable().scaledToFit().opacity(0.82)
            Canvas { context, size in
                let rect = CGRect(origin: .zero, size: size)
                var filament = Path()
                filament.move(to: CGPoint(x: -3, y: size.height * 0.72))
                filament.addCurve(to: CGPoint(x: size.width * 0.98, y: size.height * 0.26),
                                  control1: CGPoint(x: size.width * 0.23, y: size.height * 0.05),
                                  control2: CGPoint(x: size.width * 0.56, y: size.height * 0.98))
                context.stroke(filament, with: .color(.white.opacity(0.32)), lineWidth: 0.8)
                context.stroke(filament, with: .color(tint.opacity(0.22)), lineWidth: 2.4)
                context.stroke(Path(ellipseIn: rect.insetBy(dx: 0.5, dy: 0.5)),
                               with: .color(.white.opacity(0.22)), lineWidth: 0.8)
            }
        }
        .clipShape(Circle())
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// V6 设置行图标底座：灰白小切角块，取消彩色圆底。
struct VantaSettingsIconSurface: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 7)
            .fill(Color.white.opacity(16.0 / 255))
            .clipShape(VantaDiscCut())
            .allowsHitTesting(false)
    }
}
