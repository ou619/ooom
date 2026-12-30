import CoreText
import SwiftUI
import UIKit

/// V6 亮字场：字钉在 5×7 格上，丝线扫过的格子才亮。
final class VantaGlyphField {
    private let cols: Int
    private let rows: Int
    /// 只画整格里的一条竖带时：本画布第一列在整格里的列号，以及整格总列数。
    private let firstCol: Int
    private let fullCols: Int
    private var cells: [Double]
    var spines: [[SIMD3<Double>]] = []

    init(size: CGSize, firstCol: Int = 0, fullCols: Int? = nil) {
        let width = max(0, Int(ceil(Double(size.width) / VantaSilkLattice.dx)))
        cols = width
        rows = max(0, Int(ceil(Double(size.height) / VantaSilkLattice.dy)))
        self.firstCol = firstCol
        self.fullCols = fullCols ?? width
        cells = Array(repeating: 0, count: cols * rows)
    }

    /// x、y 一律用整格坐标。
    func stamp(x: Double, y: Double, radius: Double, light: Double) {
        guard radius > 0 else { return }
        let u: Double = x / VantaSilkLattice.dx - 0.5
        let v: Double = y / VantaSilkLattice.dy - 0.5
        let top = max(0, Int(ceil(v - radius)))
        let bottom = min(rows - 1, Int(floor(v + radius)))
        let left = max(firstCol, Int(ceil(u - radius)))
        let right = min(firstCol + cols - 1, Int(floor(u + radius)))
        guard top <= bottom, left <= right else { return }
        for j in top...bottom {
            for k in left...right {
                let du: Double = u - Double(k)
                let dv: Double = v - Double(j)
                let d: Double = (du * du + dv * dv) / (radius * radius)
                let value: Double = (1 - d) * light
                let i = j * cols + k - firstCol
                if d < 1 && value > cells[i] { cells[i] = value }
            }
        }
    }

    /// Glyph outlines centred on the origin, built once.
    private static let outlines: [Path] = {
        let font = UIFont.monospacedSystemFont(ofSize: 7.9, weight: .semibold) as CTFont
        let lift = (CTFontGetAscent(font) - CTFontGetDescent(font)) / 2
        return VantaSilkLattice.alphabet.map { mark -> Path in
            var chars = Array(String(mark).utf16)
            var glyphs = [CGGlyph](repeating: 0, count: chars.count)
            CTFontGetGlyphsForCharacters(font, &chars, &glyphs, chars.count)
            let width = CTFontGetAdvancesForGlyphs(font, .horizontal, &glyphs, nil, 1)
            var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: CGFloat(-width / 2), ty: lift)
            guard let shape = CTFontCreatePathForGlyph(font, glyphs[0], &flip) else { return Path() }
            return Path(shape)
        }
    }()

    /// hidden：上面盖着不透明底面的区域，整个字框落在里面的字不画。
    func paint(_ g: GraphicsContext, time: Double, hidden: [CGRect] = []) {
        let ink = Color(red: 242.0 / 255, green: 244.0 / 255, blue: 246.0 / 255)
        let glyphs = Self.outlines
        guard !glyphs.isEmpty else { return }
        // One path per opacity step, so a frame costs at most 24 fills.
        let steps = 24
        var batches = [Path](repeating: Path(), count: steps)
        let originX: Double = Double(firstCol) * VantaSilkLattice.dx
        for i in cells.indices where cells[i] > 0 {
            let row = i / cols
            let col = i % cols + firstCol
            // 整格序号和坐标：窄画布与整格画布选字、浓淡、波动一致。
            let full = row * fullCols + col
            let x: Double = Double(col) * VantaSilkLattice.dx
            let y: Double = Double(row) * VantaSilkLattice.dy
            // 字框比字格各边放宽，避免竖长符号露出的部分被漏画。
            let box = CGRect(x: x - 0.5, y: y - 2, width: 6, height: 11)
            if hidden.contains(where: { $0.contains(box) }) { continue }
            let n: Double = VantaSilkLattice.noise(full + 175)
            let wave: Double = 0.88 + 0.12 * sin(x * 0.038 + y * 0.013 - time)
            let alpha: Double = cells[i] * (0.34 + 0.74 * n) * wave
            if alpha <= 0.047 { continue }
            let pick = min(glyphs.count - 1, Int(VantaSilkLattice.noise(full + 93618) * Double(glyphs.count)))
            let level: Double = min(0.94, alpha * 0.9)
            let bin = min(steps - 1, max(0, Int(level / 0.94 * Double(steps))))
            batches[bin].addPath(glyphs[pick], transform: CGAffineTransform(translationX: CGFloat(x - originX + 2.5), y: CGFloat(y + 3.5)))
        }
        for (bin, path) in batches.enumerated() where !path.isEmpty {
            let level: Double = (Double(bin) + 0.5) / Double(steps) * 0.94
            g.fill(path, with: .color(ink.opacity(level)))
        }
    }
}

extension View {
    /// Drops the mask entirely when a frame-rate run switches it off.
    @ViewBuilder func vantaBenchMask<M: View>(@ViewBuilder _ mask: () -> M) -> some View {
        if VantaBench.off("mask") { self } else { self.mask { mask() } }
    }
}

/// Test-only switches for frame-rate runs. Release builds always return false.
enum VantaBench {
    static let syncCanvas: Bool = {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("--vanta-sync-canvas")
        #else
        return false
        #endif
    }()

    static func off(_ layer: String) -> Bool {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        return args.contains("--vanta-off-\(layer)") || args.contains("--vanta-off-all")
        #else
        return false
        #endif
    }
}
