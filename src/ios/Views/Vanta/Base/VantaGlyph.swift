import SwiftUI

enum VantaMath {
    static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

    static func clamp(_ v: Double, _ lo: Double = 0, _ hi: Double = 1) -> Double {
        max(lo, min(hi, v))
    }

    /// 与样例相同的确定性伪随机。
    static func rnd(_ n: Double) -> Double {
        let x = sin(n * 127.1 + 31.7) * 43758.5453
        return x - floor(x)
    }
}

enum VantaGlyph {
    static func pick(_ set: String, _ seed: Double) -> String {
        let chars = Array(set)
        return String(chars[Int(VantaMath.rnd(seed) * Double(chars.count))])
    }

    static func menlo(_ size: Double) -> Font {
        Font.custom(size > 9.5 ? "Menlo-Bold" : "Menlo-Regular", fixedSize: size)
    }

    static func draw(_ character: String, at point: CGPoint, angle: Double,
                     font: Font, color: Color, in context: GraphicsContext) {
        var g = context
        g.translateBy(x: point.x, y: point.y)
        g.rotate(by: .radians(angle))
        g.draw(Text(verbatim: character).font(font).foregroundColor(color), at: .zero, anchor: .center)
    }
}
