import SwiftUI

/// V6 filmRim for a nav bar button at t=0, cached as one bitmap.
@MainActor struct VantaNavRim {
    let name: String
    /// V6：.control 为 0.77，其余导航按钮 1.02。
    var film: Double = 1.02
    /// 图标或文字，按钮局部坐标。
    var ink: [CGRect] = []
    /// V6 可拖动弹页把整颗导航按钮列入避让。
    var inSheet = false
    static let pad: CGFloat = 24
    @MainActor private static let cache = NSCache<NSString, UIImage>()

    /// 画一次并缓存；图比按钮四周各大 pad。
    @MainActor func image(_ button: CGSize, scale: CGFloat) -> UIImage? {
        let key = "\(name)-\(film)-\(inSheet)-\(button)-\(ink)@\(scale)" as NSString
        if let hit = Self.cache.object(forKey: key) { return hit }
        let renderer = ImageRenderer(content: canvas(button)
            .frame(width: button.width + 2 * Self.pad, height: button.height + 2 * Self.pad)
            .environment(\.colorScheme, .dark))
        renderer.scale = scale
        guard let image = renderer.uiImage else { return nil }
        Self.cache.setObject(image, forKey: key)
        return image
    }

    private func canvas(_ button: CGSize) -> some View {
        Canvas { context, size in
            var grid = VantaSilkLattice(size: size)
            var holes: [CGRect] = ink
            if inSheet { holes.append(CGRect(origin: .zero, size: button)) }
            grid.protect(holes.map { $0.offsetBy(dx: Self.pad, dy: Self.pad) })
            draw(&grid, button)
            grid.paint(in: context, time: 0)
        }
    }

    private func draw(_ grid: inout VantaSilkLattice, _ button: CGSize) {
        let w = Double(button.width), h = Double(button.height)
        let pad = Double(Self.pad)
        let r: Double = max(1, min(18, w / 3, h / 3))
        let total: Double = 2 * (w - 4 * r + h + Double.pi * r)
        var hash: Int32 = 43
        for c in name.utf16 { hash = hash &* 31 &+ Int32(c) }
        let seed: Double = VantaSilkLattice.noise(Int(hash)) * 16
        let phi: Double = seed * 9.4
        // design.film 0.79，小号 0.93。
        let amp: Double = film * 0.79 * 0.93
        let path = VantaGroupArms(groups: [])

        func point(_ s: Double, _ off: Double) -> (x: Double, y: Double) {
            let p = path.point(s, off, w, h, r)
            return (p.x + pad, p.y + pad)
        }

        let count = Int(ceil(total / 4.8))
        for i in 0..<count {
            let s: Double = total * Double(i) / Double(count)
            let phase: Double = phi + s * 0.043
            let inner: Double = 0.81 * sin(0.092 * s + seed) + 0.27 * sin(phase)
            let braid: Double = 0.5 + 0.5 * cos(phase + inner)
            let swell: Double = 0.5 + 0.5 * sin(s * 0.028 + phi + 0.79 * cos(phase))
            let knot: Double = braid * braid * (0.44 + 0.56 * swell)
            let grain: Double = VantaSilkLattice.noise(i * 67 + Int(seed * 8191))
            let keep: Double = VantaSilkLattice.noise(i * 317 + Int(seed * 873))
            if knot < 0.23 || grain < 0.21 || keep >= 0.6 { continue }
            let twist: Double = sin(phase * 1.23 + sin(seed)) + 0.63 * cos(s * 0.11 + phi)
            let wave: Double = 0.5 + 0.5 * cos(s * 0.034 + phi + sin(phase) * 0.74)
            let body: Double = 0.16 + 0.78 * knot + 0.12 * swell + 0.29 * pow(wave, 5)
            let weight: Double = amp * body * (0.51 + 0.54 * grain)
            let core = point(s, twist * 1.65)
            grid.stamp(core.x, core.y, 1.08 + 0.34 * knot, weight)
            if knot < 0.61 || grain < 0.55 { continue }
            for sign in [-1.0, 1.0] {
                let at = point(s, sign * (3.8 + 5.9 * knot) + 2.6 * twist)
                grid.stamp(at.x, at.y, 0.79 + 0.56 * knot, weight * (sign > 0 ? 0.84 : 0.52))
            }
        }

        // 小号按钮只有一条长须。
        if VantaSilkLattice.noise(Int(seed * 7318)) >= 0.6 { return }
        let anchor: Double = total * (0.18 + 0.64 * VantaSilkLattice.noise(Int(phi * 917)))
        let dir: Double = sin(phi) > 0 ? 1 : -1
        let length: Double = min(total * 0.29, 56)
        let curl: Double = 7 * (1 + 0.28 * sin(phi))
        let growth: Double = 0.66 + 0.31 * sin(phi)
        var knots: [SIMD3<Double>] = []
        for j in 0...11 {
            let p = Double(j) / 11
            let a: Double = p * growth
            let arc: Double = sin(Double.pi * p)
            let out: Double = sin(a * 6 + phi) * arc * curl + arc * 3
            let at = point(anchor + dir * length * a, out)
            knots.append(SIMD3(at.x, at.y, (0.54 + 0.31 * arc) * (1 - p * p * p)))
        }
        VantaEmbrace(seed: 0).strand(&grid, knots, phi, amp * 1.07, 0.9)
    }
}
