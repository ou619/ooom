import SwiftUI

/// V6 filmRim for the composer, drawn still. The long tentacles stay in VantaGripStrands.
struct VantaComposerRim: View {
    private static let pad: Double = 14
    private let holes: [CGRect]

    init(holes: [CGRect] = []) { self.holes = holes }

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            // The sample's canvas also lays the dim page glyphs over the composer.
            // Reuse the page field, aligned to screen space so the cells line up.
            if !reduceTransparency {
                GeometryReader { proxy in
                    let global = proxy.frame(in: .global)
                    let screen = UIScreen.main.bounds.size
                    VantaFieldBackground()
                        .frame(width: screen.width, height: screen.height)
                        .offset(x: -global.minX, y: -global.minY)
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                        .clipShape(VantaComposerOutline())
                }
            }
            Canvas { context, size in
                var grid = VantaSilkLattice(size: size)
                grid.protect(holes.map { $0.offsetBy(dx: CGFloat(Self.pad), dy: CGFloat(Self.pad)) })
                Self.draw(&grid, size)
                grid.paint(in: context, time: 0)
            }
            .padding(-CGFloat(Self.pad))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func draw(_ grid: inout VantaSilkLattice, _ size: CGSize) {
        let w: Double = Double(size.width) - 2 * pad
        let h: Double = Double(size.height) - 2 * pad
        guard w > 40, h > 20 else { return }
        // V6's compositor receives parseFloat(borderRadius), so its rimPath
        // uses the leading 28pt radius even though the native shape has 28/17
        // corners. Keep the silk on the same path as the sample renderer.
        let r: Double = min(28, w / 3, h / 3)
        let a: Double = w - 2 * r
        let d: Double = h - 2 * r
        let z: Double = Double.pi * r / 2
        let half: Double = a + d + 2 * z
        let total: Double = half * 2

        func point(_ at: Double, _ offset: Double) -> (Double, Double) {
            var s: Double = at
            let flip = s >= half
            if flip { s -= half }
            let x: Double
            let y: Double
            if s < a {
                x = r + s
                y = -offset
            } else if s < a + z {
                let u: Double = (s - a) / r
                x = w - r + sin(u) * (r + offset)
                y = r - cos(u) * (r + offset)
            } else if s < a + z + d {
                x = w + offset
                y = r + s - a - z
            } else {
                let u: Double = (s - a - z - d) / r
                x = w - r + cos(u) * (r + offset)
                y = h - r + sin(u) * (r + offset)
            }
            let px: Double = flip ? w - x : x
            let py: Double = flip ? h - y : y
            return (px + pad, py + pad)
        }

        // Same element seed as the sample's input/base/composer/1 (also used by VantaGrip).
        let seed: Double = 14.415726039558649
        let phi: Double = seed * 9.4
        let count = Int(ceil(total / 6.1))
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
            let bud: Double = pow(wave, 5)
            let body: Double = 0.16 + 0.78 * knot + 0.12 * swell + 0.29 * bud
            let weight: Double = 1.2 * body * (0.51 + 0.54 * grain)
            let core = point(s, twist * 1.65)
            grid.stamp(core.0, core.1, 1.08 + 0.34 * knot, weight)
            if knot < 0.61 || grain < 0.55 { continue }
            let spread: Double = 3.8 + 5.9 * knot
            let outer = point(s, spread + 2.6 * twist)
            grid.stamp(outer.0, outer.1, 0.79 + 0.56 * knot, weight * 0.84)
            let near = point(s, -spread + 2.6 * twist)
            grid.stamp(near.0, near.1, 0.79 + 0.56 * knot, weight * 0.52)
        }
    }
}
