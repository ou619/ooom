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

/// V6 instrument() uses a 24-unit viewBox, with separate stroke weights.
struct VantaHomeMark: View {
    enum Symbol { case newChat, search }
    let symbol: Symbol

    var body: some View {
        let side: CGFloat = symbol == .newChat ? 27 : 25
        Canvas { canvas, size in
            canvas.scaleBy(x: size.width / 24, y: size.height / 24)
            var outline = Path(), detail = Path()
            if symbol == .newChat {
                outline.move(to: CGPoint(x: 3, y: 11.2))
                outline.addCurve(to: CGPoint(x: 12.6, y: 3), control1: CGPoint(x: 3, y: 5.8), control2: CGPoint(x: 6.2, y: 3))
                outline.addCurve(to: CGPoint(x: 21, y: 11.2), control1: CGPoint(x: 18.1, y: 3), control2: CGPoint(x: 21, y: 6))
                outline.addCurve(to: CGPoint(x: 11.5, y: 19.5), control1: CGPoint(x: 21, y: 16.8), control2: CGPoint(x: 17.4, y: 19.5))
                outline.addLine(to: CGPoint(x: 9, y: 19.5))
                outline.addLine(to: CGPoint(x: 3.8, y: 21.6))
                outline.addLine(to: CGPoint(x: 4.7, y: 16.6))
                outline.addQuadCurve(to: CGPoint(x: 3, y: 11.2), control: CGPoint(x: 2.86, y: 14.24))
                outline.closeSubpath()
                detail.move(to: CGPoint(x: 12, y: 7.35))
                detail.addLine(to: CGPoint(x: 12, y: 15.35))
                detail.move(to: CGPoint(x: 8, y: 11.35))
                detail.addLine(to: CGPoint(x: 16, y: 11.35))
            } else {
                outline.addEllipse(in: CGRect(x: 3.2, y: 3.2, width: 13.8, height: 13.8))
                outline.move(to: CGPoint(x: 15.3, y: 15.3))
                outline.addLine(to: CGPoint(x: 20.8, y: 20.8))
                for offset: CGFloat in [-1, 1] {
                    detail.move(to: CGPoint(x: 10.1 + offset * 3.1, y: 10.1))
                    detail.addLine(to: CGPoint(x: 10.1 + offset * 4.4, y: 10.1))
                    detail.move(to: CGPoint(x: 10.1, y: 10.1 + offset * 3.1))
                    detail.addLine(to: CGPoint(x: 10.1, y: 10.1 + offset * 4.4))
                }
            }
            let outer = StrokeStyle(lineWidth: symbol == .newChat ? 1.95 : 1.8, lineCap: .round, lineJoin: .round)
            let inner = StrokeStyle(lineWidth: symbol == .newChat ? 2.25 : 1.3, lineCap: .round)
            canvas.stroke(outline, with: .color(.white), style: outer)
            canvas.stroke(detail, with: .color(.white), style: inner)
        }
        .frame(width: side, height: side)
        .shadow(color: .black.opacity(0.6), radius: 1.5, y: 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Keep the drawing inside the original 56pt interactive disc.
struct VantaNewChatDisc: View {
    var body: some View {
        Circle()
            .fill(LinearGradient(stops: [
                .init(color: VantaPalette.rgb(96, 99, 106), location: 0),
                .init(color: VantaPalette.rgb(21, 22, 24, 239.0 / 255), location: 0.45),
                .init(color: VantaPalette.rgb(8, 9, 11, 240.0 / 255), location: 1)
            ], startPoint: UnitPoint(x: 0.18, y: -0.1), endPoint: UnitPoint(x: 0.82, y: 1.1)))
            .overlay(Circle().fill(RadialGradient(colors: [VantaPalette.rgb(192, 199, 215, 0.33), .clear],
                                                   center: UnitPoint(x: 0.74, y: 0.99), startRadius: 0, endRadius: 34)))
            .overlay(Circle().fill(RadialGradient(stops: [
                .init(color: VantaPalette.rgb(84, 87, 93, 122.0 / 255), location: 0.04),
                .init(color: VantaPalette.rgb(40, 42, 45, 140.0 / 255), location: 0.66),
                .init(color: .clear, location: 0.9)
            ], center: UnitPoint(x: 0.5, y: 0.57), startRadius: 0, endRadius: 39)))
            .overlay(Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.50), .white.opacity(0.06), .white.opacity(0.24)],
                                                           startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
            .frame(width: 54, height: 54)
            .shadow(color: .black.opacity(0.44), radius: 8.5, y: 6)
            .overlay { VantaHomeMark(symbol: .newChat) }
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

/// V6 nav glyphs (24-unit viewBox, 23pt). Drawn into images so the bar
/// button gets a real intrinsic size.
enum VantaNavGlyph {
    static let settings = image { c in
        let points: [(CGFloat, CGFloat)] = [
            (10, 2.5), (14, 2.5), (14.7, 4.9), (16.7, 5.8), (19, 5.1), (21.1, 8.6),
            (19.3, 10.5), (19.3, 13.4), (21.1, 15.4), (19, 18.9), (16.6, 18.1),
            (14.7, 19.1), (14, 21.5), (10, 21.5), (9.3, 19.1), (7.3, 18.1), (5, 18.9),
            (2.9, 15.4), (4.7, 13.4), (4.7, 10.5), (2.9, 8.6), (5, 5.1), (7.4, 5.8),
            (9.3, 4.9)
        ]
        c.setLineWidth(1.8)
        c.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
        c.closePath()
        c.strokePath()
        c.strokeEllipse(in: CGRect(x: 8.75, y: 8.75, width: 6.5, height: 6.5))
    }

    static let tools = image { c in
        c.setLineWidth(2.2)
        c.move(to: CGPoint(x: 4.2, y: 6))
        c.addLine(to: CGPoint(x: 10.7, y: 12))
        c.addLine(to: CGPoint(x: 4.2, y: 18))
        c.move(to: CGPoint(x: 12.5, y: 17.4))
        c.addLine(to: CGPoint(x: 20, y: 17.4))
        c.strokePath()
        c.setAlpha(0.6)
        c.setLineWidth(1.25)
        c.move(to: CGPoint(x: 18.4, y: 6.2))
        c.addLine(to: CGPoint(x: 18.4, y: 11.2))
        c.strokePath()
    }

    private static func image(_ draw: @escaping (CGContext) -> Void) -> UIImage {
        let size = CGSize(width: 23, height: 23)
        return UIGraphicsImageRenderer(size: size).image { renderer in
            let c = renderer.cgContext
            c.scaleBy(x: size.width / 24, y: size.height / 24)
            c.setStrokeColor(UIColor.black.cgColor)
            c.setLineCap(.round)
            c.setLineJoin(.round)
            draw(c)
        }.withRenderingMode(.alwaysTemplate)
    }
}
