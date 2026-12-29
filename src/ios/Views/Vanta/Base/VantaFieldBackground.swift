import SwiftUI
import UIKit

/// V6 暗字底场：5×7 字格，字不动，按尺寸画一次缓存成图。
struct VantaFieldBackground: View {
    private static let cache: NSCache<NSValue, UIImage> = {
        let cache = NSCache<NSValue, UIImage>()
        cache.countLimit = 4
        return cache
    }()

    var body: some View {
        GeometryReader { proxy in
            if proxy.size.width >= 1 && proxy.size.height >= 1 {
                Image(uiImage: Self.image(proxy.size))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func image(_ size: CGSize) -> UIImage {
        let key = NSValue(cgSize: size)
        if let hit = cache.object(forKey: key) { return hit }
        let made = render(size)
        cache.setObject(made, forKey: key)
        return made
    }

    private static func render(_ size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = min(2, UIScreen.main.scale)
        let font = UIFont.monospacedSystemFont(ofSize: 7.9, weight: .semibold)
        let marks = VantaSilkLattice.alphabet
        let w = Double(size.width), h = Double(size.height)
        let cols = Int(ceil(w / VantaSilkLattice.dx))
        let rows = Int(ceil(h / VantaSilkLattice.dy))
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            for i in 0..<(cols * rows) {
                let n = VantaSilkLattice.noise(i + 175)
                // V6: cut 0.52，field 160
                if n < 1 - (1 - 0.52) * 160 / 100 { continue }
                let x = Double(i % cols) * VantaSilkLattice.dx
                let y = Double(i / cols) * VantaSilkLattice.dy
                let u = x / w, v = y / h
                let a: Double = 9 * u + 3 * v + 1.7 * sin(10 * v + 3 * u) + 0.37 * cos(0.042 * x - 0.023 * y)
                let b: Double = 12 * v - 4 * u + 1.4 * cos(7 * u + v) + 0.28 * sin(0.053 * y + 0.031 * x)
                let margin: Double = max(abs(u - 0.5) * 2, abs(v - 0.5) * 1.8)
                let wave: Double = pow(0.5 + 0.5 * sin(a * 2 + sin(b)), 3)
                let ridge: Double = pow(cos(b * 2), 6)
                let density: Double = (0.031 + 0.157 * margin * margin) * (0.19 + 0.88 * wave + 0.42 * ridge)
                let alpha: Double = density * pow(n, 1.36) * 0.43
                if alpha <= 0.008 { continue }
                let pick = Int(VantaSilkLattice.noise(i + 93618) * Double(marks.count))
                let ink = UIColor(red: 242.0 / 255, green: 244.0 / 255, blue: 246.0 / 255, alpha: CGFloat(min(alpha * 0.86, 1)))
                let point = CGPoint(x: x, y: y + 6 - Double(font.ascender))
                String(marks[pick]).draw(at: point, withAttributes: [.font: font, .foregroundColor: ink])
            }
        }
    }
}

/// 聊天页底：纯色底加暗字底场，铺满安全区。
struct VantaChatBackdrop: View {
    var body: some View {
        ZStack {
            VantaPalette.rgb(3, 4, 4)
            VantaFieldBackground()
            VantaBackdropRim()
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// List 与 Form 页面：藏掉系统底，垫上暗字底场。
    func vantaPageBackdrop() -> some View {
        scrollContentBackground(.hidden)
            .background(VantaChatBackdrop())
            .background(VantaNavRimInstaller())
    }
}
