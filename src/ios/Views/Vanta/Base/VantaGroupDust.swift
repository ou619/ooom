import SwiftUI

/// V6 panel rim dust on the two sides of a grouped row, drawn still.
struct VantaGroupDust: View {
    @State private var seed = Int.random(in: 0..<100_000)

    var body: some View {
        Canvas { context, size in
            let ink = VantaPalette.rgb(242, 244, 246)
            let marks = VantaSilkLattice.alphabet
            for side in 0..<2 {
                var i = seed + side * 977
                var y = 3.5
                let x: Double = side == 0 ? 2.4 : Double(size.width) - 2.4
                while y < Double(size.height) {
                    let tide: Double = sin(Double(i) * 0.9) + cos(Double(i) * 1.7)
                    if tide >= 0.06 && VantaSilkLattice.noise(i * 31 + 9) >= 0.29 {
                        let light: Double = (0.31 + 0.1 * tide) * (0.28 + VantaSilkLattice.noise(i * 29 + 43))
                        let grain: Double = 0.34 + 0.74 * VantaSilkLattice.noise(i + 175)
                        let pick = Int(VantaSilkLattice.noise(i + 93618) * Double(marks.count))
                        var g = context
                        g.opacity = min(0.94, light * grain * 0.9)
                        g.draw(Text(verbatim: String(marks[pick]))
                            .font(.system(size: 7.9, weight: .semibold, design: .monospaced))
                            .foregroundColor(ink), at: CGPoint(x: x, y: y))
                    }
                    i += 1
                    y += 6.3
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
