import SwiftUI

/// V6 首页会话头像底座：静态字母纹理加细边，不给每一行挂持续动画。
struct VantaAvatarSurface: View {
    let tint: Color

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            context.fill(Path(ellipseIn: rect), with: .color(VantaPalette.gray(7)))
            let marks = Array("VANTAXMWQKYZJR0#%&*+")
            for i in 0..<18 {
                let n = VantaSilkLattice.noise(i + 401)
                let x = size.width * (0.12 + CGFloat(VantaSilkLattice.noise(i + 91)) * 0.76)
                let y = size.height * (0.10 + CGFloat(VantaSilkLattice.noise(i + 173)) * 0.80)
                let alpha = 0.10 + n * 0.18
                let font = Font.system(size: 6.5, weight: .semibold, design: .monospaced)
                context.draw(
                    context.resolve(Text(verbatim: String(marks[i % marks.count]))
                        .font(font)
                        .foregroundColor(.white.opacity(alpha))),
                    at: CGPoint(x: x, y: y)
                )
            }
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
        .clipShape(Circle())
        .allowsHitTesting(false)
    }
}

/// V6 设置行图标底座：灰白小切角块，取消彩色圆底。
struct VantaSettingsIconSurface: View {
    var body: some View {
        UnevenRoundedRectangle(topLeadingRadius: 7, bottomLeadingRadius: 2,
                               bottomTrailingRadius: 7, topTrailingRadius: 2,
                               style: .continuous)
            .fill(VantaPalette.gray(255, 0.10))
            .overlay {
                UnevenRoundedRectangle(topLeadingRadius: 7, bottomLeadingRadius: 2,
                                       bottomTrailingRadius: 7, topTrailingRadius: 2,
                                       style: .continuous)
                    .stroke(VantaPalette.gray(255, 0.12), lineWidth: 0.6)
            }
            .allowsHitTesting(false)
    }
}
