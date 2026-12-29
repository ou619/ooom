import SwiftUI

/// V6 亮字场：字钉在 5×7 格上，丝线扫过的格子才亮。
final class VantaGlyphField {
    private let cols: Int
    private let rows: Int
    private var cells: [Double]
    var spines: [[SIMD3<Double>]] = []

    init(size: CGSize) {
        cols = max(0, Int(ceil(Double(size.width) / VantaSilkLattice.dx)))
        rows = max(0, Int(ceil(Double(size.height) / VantaSilkLattice.dy)))
        cells = Array(repeating: 0, count: cols * rows)
    }

    func stamp(x: Double, y: Double, radius: Double, light: Double) {
        guard radius > 0 else { return }
        let u: Double = x / VantaSilkLattice.dx - 0.5
        let v: Double = y / VantaSilkLattice.dy - 0.5
        let top = max(0, Int(ceil(v - radius)))
        let bottom = min(rows - 1, Int(floor(v + radius)))
        let left = max(0, Int(ceil(u - radius)))
        let right = min(cols - 1, Int(floor(u + radius)))
        guard top <= bottom, left <= right else { return }
        for j in top...bottom {
            for k in left...right {
                let du: Double = u - Double(k)
                let dv: Double = v - Double(j)
                let d: Double = (du * du + dv * dv) / (radius * radius)
                let value: Double = (1 - d) * light
                let i = j * cols + k
                if d < 1 && value > cells[i] { cells[i] = value }
            }
        }
    }

    func paint(_ g: GraphicsContext, time: Double) {
        let ink = Color(red: 242.0 / 255, green: 244.0 / 255, blue: 246.0 / 255)
        let glyphs = VantaSilkLattice.alphabet.map { mark in
            g.resolve(Text(verbatim: String(mark))
                .font(.system(size: 7.9, weight: .semibold, design: .monospaced))
                .foregroundColor(ink))
        }
        guard !glyphs.isEmpty else { return }
        var pen = g
        for i in cells.indices where cells[i] > 0 {
            let x: Double = Double(i % cols) * VantaSilkLattice.dx
            let y: Double = Double(i / cols) * VantaSilkLattice.dy
            let n: Double = VantaSilkLattice.noise(i + 175)
            let wave: Double = 0.88 + 0.12 * sin(x * 0.038 + y * 0.013 - time)
            let alpha: Double = cells[i] * (0.34 + 0.74 * n) * wave
            if alpha <= 0.047 { continue }
            let pick = min(glyphs.count - 1, Int(VantaSilkLattice.noise(i + 93618) * Double(glyphs.count)))
            pen.opacity = min(0.94, alpha * 0.9)
            pen.draw(glyphs[pick], at: CGPoint(x: x + 2.5, y: y + 3.5), anchor: .center)
        }
    }
}

/// Test-only switches for frame-rate runs. Release builds always return false.
enum VantaBench {
    static func off(_ layer: String) -> Bool {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        return args.contains("--vanta-off-\(layer)") || args.contains("--vanta-off-all")
        #else
        return false
        #endif
    }
}
