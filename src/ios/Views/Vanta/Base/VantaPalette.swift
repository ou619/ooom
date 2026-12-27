import SwiftUI

enum VantaPalette {
    static func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> Color {
        Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: a)
    }

    static func gray(_ v: Double, _ a: Double = 1) -> Color { rgb(v, v, v, a) }

    static let dot = gray(222)
    static let shellRadius: CGFloat = 29
}

/// 确认框与删除面板的深黑壳（--body6 与 --lip）。
struct VantaShellBackground: View {
    var cornerRadius: CGFloat = VantaPalette.shellRadius

    var body: some View {
        Canvas { context, size in
            let w = Double(size.width), h = Double(size.height)
            let rect = CGRect(origin: .zero, size: size)
            let shape = Path(roundedRect: rect, cornerRadius: cornerRadius, style: .circular)

            var fill = context
            fill.clip(to: shape)
            fill.translateBy(x: w * 0.17, y: h * -0.13)
            fill.scaleBy(x: w * 1.1, y: h * 0.62)
            let body = Gradient(stops: [
                .init(color: VantaPalette.gray(36), location: 0),
                .init(color: VantaPalette.gray(16), location: 0.47),
                .init(color: VantaPalette.gray(8), location: 0.92)
            ])
            fill.fill(Path(CGRect(x: -10, y: -10, width: 20, height: 20)),
                      with: .radialGradient(body, center: .zero, startRadius: 0, endRadius: 1))

            let angle = 132.0 * Double.pi / 180
            let dx = sin(angle), dy = -cos(angle)
            let half = (abs(w * dx) + abs(h * dy)) / 2
            let lip = Gradient(stops: [
                .init(color: .white.opacity(100.0 / 255), location: 0),
                .init(color: .white.opacity(22.0 / 255), location: 0.20),
                .init(color: .white.opacity(8.0 / 255), location: 0.44),
                .init(color: .white.opacity(55.0 / 255), location: 0.77),
                .init(color: .white.opacity(16.0 / 255), location: 0.93)
            ])
            let edge = Path(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5),
                            cornerRadius: cornerRadius - 0.5, style: .circular)
            context.stroke(edge, with: .linearGradient(
                lip,
                startPoint: CGPoint(x: w / 2 - dx * half, y: h / 2 - dy * half),
                endPoint: CGPoint(x: w / 2 + dx * half, y: h / 2 + dy * half)), lineWidth: 1)
        }
    }
}
