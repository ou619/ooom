import QuartzCore
import SwiftUI

/// Text and icons the composer silk has to keep clear of.
struct VantaInkKey: PreferenceKey {
    static let defaultValue: [Anchor<CGRect>] = []
    static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) {
        value += nextValue()
    }
}

extension View {
    func vantaInk() -> some View {
        anchorPreference(key: VantaInkKey.self, value: .bounds) { [$0] }
    }
}

/// 托丝落笔：stamp 记字符格亮度，thread 记丝线节点，paint 一次画出。
struct VantaSilkLattice {
    static let dx = 5.0
    static let dy = 7.0
    static let alphabet = Array("VANTAXMWQKYZJR0#%&*+;:,./|><={}")

    private let width: Double
    private let height: Double
    private let cols: Int
    private let rows: Int
    private var cells: [Double]
    private var veins: [[SIMD3<Double>?]] = []
    private var shade: [Double] = []
    /// 细丝用的避让值，不含框外文字。
    private var silkShade: [Double] = []

    init(size: CGSize) {
        width = max(1, Double(size.width))
        height = max(1, Double(size.height))
        cols = Int(ceil(width / Self.dx))
        rows = Int(ceil(height / Self.dy))
        cells = Array(repeating: 0, count: cols * rows)
    }

    /// V6 guard(): dims glyphs and silk near text and controls.
    /// `ink` 是框外文字：只淡字符，连续细丝不因它断开。
    mutating func protect(_ rects: [CGRect], ink: [CGRect] = []) {
        shade = Array(repeating: 1, count: cells.count)
        soften(rects)
        silkShade = shade
        soften(ink)
    }

    private mutating func soften(_ rects: [CGRect]) {
        for b in rects {
            let j0 = max(0, Int(floor((Double(b.minY) - 15) / Self.dy)))
            let j1 = min(rows, Int(ceil((Double(b.maxY) + 15) / Self.dy)))
            let k0 = max(0, Int(floor((Double(b.minX) - 15) / Self.dx)))
            let k1 = min(cols, Int(ceil((Double(b.maxX) + 15) / Self.dx)))
            guard j0 < j1, k0 < k1 else { continue }
            for j in j0..<j1 {
                for k in k0..<k1 {
                    let x = Double(k) * Self.dx + 2.5, y = Double(j) * Self.dy + 3.5
                    let u = max(0, Double(b.minX) - x, x - Double(b.maxX))
                    let v = max(0, Double(b.minY) - y, y - Double(b.maxY))
                    let i = j * cols + k
                    shade[i] = min(shade[i], (u * u + v * v) / 155)
                }
            }
        }
    }

    mutating func stamp(_ x: Double, _ y: Double, _ r: Double, _ light: Double) {
        guard r > 0 else { return }
        let u = x / Self.dx - 0.5, v = y / Self.dy - 0.5
        let j0 = max(0, Int(ceil(v - r))), j1 = min(rows - 1, Int(floor(v + r)))
        let k0 = max(0, Int(ceil(u - r))), k1 = min(cols - 1, Int(floor(u + r)))
        guard j0 <= j1, k0 <= k1 else { return }
        for j in j0...j1 {
            for k in k0...k1 {
                let ox = u - Double(k), oy = v - Double(j)
                let d = (ox * ox + oy * oy) / (r * r)
                let index = j * cols + k
                if d < 1 && (1 - d) * light > cells[index] { cells[index] = (1 - d) * light }
            }
        }
    }

    mutating func thread(_ x: Double, _ y: Double, _ r: Double, begin: Bool) {
        if begin { veins.append([]) }
        guard !veins.isEmpty else { return }
        let keep = x >= 0 && x < width && y >= 0 && y < height && r > 0.08
        let dim = silkShade.isEmpty || !keep ? 1 : silkShade[Int(y / Self.dy) * cols + Int(x / Self.dx)]
        veins[veins.count - 1].append(keep && dim * r > 0.08 ? SIMD3(x, y, dim * r) : nil)
    }

    /// 样例的 noise(n)：32 位整数散列，返回 0 到 1。
    static func noise(_ n: Int) -> Double {
        var h = UInt32(truncatingIfNeeded: n)
        h = (h ^ (h >> 16)) &* 0x45d9f3b
        h = (h ^ (h >> 16)) &* 0x45d9f3b
        return Double(h ^ (h >> 16)) / 4294967296
    }

    /// paint 的逐格噪声表：只随格子序号变，与画布尺寸、字体、颜色、倍率无关。超出表长时现算。
    private static let tableCount = 32_768
    private static let grains: [Double] = (0..<tableCount).map { VantaSilkLattice.noise($0 + 175) }
    private static let picks: [UInt8] = (0..<tableCount).map {
        UInt8(Int(VantaSilkLattice.noise($0 + 93618) * Double(VantaSilkLattice.alphabet.count)))
    }

    func paint(in context: GraphicsContext, time: Double, level: Double = 1) {
        #if DEBUG
        let vantaPaintStart = CACurrentMediaTime()
        defer {
            ScrollMetricsRecorder.shared.record(kind: "silkpaint",
                a: (CACurrentMediaTime() - vantaPaintStart) * 1000,
                b: Double(veins.count))
        }
        #endif
        let font = Font.system(size: 7.9, weight: .semibold, design: .monospaced)
        let ink = VantaPalette.rgb(242, 244, 246)
        let marks = Self.alphabet.map {
            context.resolve(Text(verbatim: String($0)).font(font).foregroundColor(ink))
        }
        // One context copy for all glyphs; opacity is set per glyph.
        var pen = context
        let grains = Self.grains, picks = Self.picks
        for i in cells.indices where cells[i] > 0 {
            let x = Double(i % cols) * Self.dx
            let y = Double(i / cols) * Self.dy
            let grain = i < grains.count ? grains[i] : Self.noise(i + 175)
            let wave = 0.88 + 0.12 * sin(x * 0.038 + y * 0.013 - time)
            let alpha = cells[i] * level * (0.34 + 0.74 * grain) * wave * (shade.isEmpty ? 1 : shade[i])
            if alpha <= 0.047 { continue }
            let pick = i < picks.count ? Int(picks[i]) : Int(Self.noise(i + 93618) * Double(marks.count))
            pen.opacity = min(0.94, alpha * 0.90)
            pen.draw(marks[pick], at: CGPoint(x: x + 2.4, y: y + 3.4), anchor: .center)
        }
        func fillVeins(_ target: GraphicsContext) {
            for vein in veins {
                for side in 0..<2 {
                    var path = Path()
                    var start = 0
                    for i in 0...vein.count {
                        if i < vein.count && vein[i] != nil { continue }
                        if i - start > 3 { addRibbon(&path, vein, start, i, side) }
                        start = i + 1
                    }
                    let alpha = (side == 1 ? 0.42 : 0.61) * level
                    target.fill(path, with: .color(VantaPalette.rgb(235, 237, 242, alpha)))
                }
            }
        }
        // 只有框外文字会让 shade 低于 silkShade。
        let faded = shade == silkShade ? [] : shade.indices.filter { shade[$0] < silkShade[$0] }
        if veins.isEmpty || faded.isEmpty {
            fillVeins(context)
            return
        }
        // 单独一层：擦淡只作用于细丝，不碰字符和底下内容。
        context.drawLayer { layer in
            fillVeins(layer)
            layer.blendMode = .destinationOut
            for i in faded {
                let cell = CGRect(x: Double(i % cols) * Self.dx, y: Double(i / cols) * Self.dy,
                                  width: Self.dx, height: Self.dy)
                layer.fill(Path(cell), with: .color(.black.opacity(1 - shade[i] / silkShade[i])))
            }
        }
    }

    private func addRibbon(_ path: inout Path, _ vein: [SIMD3<Double>?],
                           _ start: Int, _ end: Int, _ side: Int) {
        // 去程和回程共用同一组 sin、hypot，每个节点只算一次。
        var back: [CGPoint] = []
        back.reserveCapacity(end - start)
        for k in start..<end {
            guard let p = vein[k],
                  let a = vein[max(start, k - 1)],
                  let b = vein[min(end - 1, k + 1)] else { continue }
            let u = b.x - a.x, v = b.y - a.y
            let edge = min(1, Double(k - start) / 4, Double(end - k - 1) / 4)
            let offset = side == 1 ? 3.7 * sin(Double(k) * 0.09) * p.z : 0
            let half = p.z * edge * (side == 1 ? 0.42 : 1.12)
            let length = max(0.1, hypot(u, v))
            let d = (offset + half) / length, e = (offset - half) / length
            let point = CGPoint(x: p.x - v * d, y: p.y + u * d)
            if k == start { path.move(to: point) } else { path.addLine(to: point) }
            back.append(CGPoint(x: p.x - v * e, y: p.y + u * e))
        }
        for point in back.reversed() { path.addLine(to: point) }
        path.closeSubpath()
    }
}

/// V6 四角托丝（crown6），入场 0.62s。覆盖在深黑壳上并向外扩绘。
struct VantaCrown: View {
    var openedAt: Date
    var small: Bool = false
    /// 确认框 0.78，删除面板 0.96
    var level: Double = 0.78
    var sideGap: CGFloat = 48
    var bottomGap: CGFloat = 26

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false

    init(openedAt: Date, small: Bool = false, level: Double = 0.78,
         sideGap: CGFloat = 48, bottomGap: CGFloat = 26) {
        self.openedAt = openedAt
        self.small = small
        self.level = level
        self.sideGap = sideGap
        self.bottomGap = bottomGap
    }

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: 1.0 / 30,
                                    paused: reduceMotion || !visible || scenePhase != .active)) { timeline in
                Canvas { context, size in
                    draw(context, size: size, date: timeline.date)
                }
            }
            .frame(width: proxy.size.width + 176, height: proxy.size.height + 160)
            .offset(x: -88, y: -64)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { visible = true }
        .onDisappear { visible = false }
    }

    private func draw(_ context: GraphicsContext, size: CGSize, date: Date) {
        var grid = VantaSilkLattice(size: size)
        let w = Double(size.width) - 176, h = Double(size.height) - 160
        let elapsed = max(0, date.timeIntervalSince(openedAt))
        let age = reduceMotion ? 1 : min(1, elapsed / 0.62)
        let time = elapsed * 0.66
        let turn = reduceMotion ? 0 : sin(time * 0.85)
        let space = VantaMath.clamp(Double(sideGap) / 48, 0.17, 1)
        let low = VantaMath.clamp(Double(bottomGap) / 26, 0.18, 1)
        func D(_ a: Double) -> Double { -a * space }
        func H(_ v: Double) -> Double { h + v * low }

        func flow(_ knots: [(Double, Double, Double)], _ sgn: Double,
                  _ weight: Double, _ lag: Double, _ filigree: Bool) {
            let pts = knots.map { SIMD3<Double>(88 + (sgn > 0 ? $0.0 : w - $0.0), 64 + $0.1, $0.2) }
            let eased = Double(pts.count - 1) * smooth((age - lag) / (1 - lag))
            if eased < 0.01 { return }
            var first = true
            var idx = 0
            var k = 0
            while Double(k) < eased {
                let p = pts[k], q = pts[k + 1]
                let a = k > 0 ? pts[k - 1] : p
                let d = k + 2 < pts.count ? pts[k + 2] : q
                let steps = Int(ceil(hypot(p.x - q.x, p.y - q.y) / 2)) + 1
                var j = 0
                while j < steps && Double(k) + Double(j) / Double(steps) <= eased {
                    let u = Double(j) / Double(steps)
                    let c1 = q - a
                    let c2 = 2 * a - 5 * p + 4 * q - d
                    let c3 = 3 * (p - q) + d - a
                    let inner = c2 + u * c3
                    let b = p + 0.5 * u * (c1 + u * inner)
                    let l = Double(idx) * 0.17 + lag * 21 + sgn * 0.43
                    let tip = min(1, (eased - Double(k) - u) * 3)
                    let rad = max(0, b.z) * weight * (0.91 + 0.09 * cos(l)) * tip
                    grid.thread(b.x, b.y, rad, begin: first)
                    first = false
                    if idx % 3 == 0 {
                        grid.stamp(b.x + 2 * sin(l), b.y + 1.4 * cos(l), 0.8 + rad * 0.86, rad * 0.99)
                    }
                    if filigree && idx % 4 == 1 {
                        grid.stamp(b.x + 6 * sin(l), b.y + 6 * cos(l), 0.9 + rad * 0.42, rad * 0.54)
                        grid.stamp(b.x - 9 * sin(l), b.y - 8 * cos(l), 0.87, rad * 0.35)
                    }
                    j += 1
                    idx += 1
                }
                k += 1
            }
        }

        for s in [1.0, -1.0] {
            let L = s > 0
            let u: Double = L ? 0.62 : 0.42
            flow([(D(76), H(L ? 83 : 53), 0.08), (D(32), H(L ? 45 : 29), 0.43), (D(16), H(7), 0.84),
                  (D(3), h - 14, 1.24), (D(6), h - 40, 0.83), (D(20 + turn * 2), h * 0.61, 0.41),
                  (D(9), h * (1 - u), 0.18), (D(4), h * (1 - u) + 10, 0.01)], s, 1.18, 0.03, true)
            flow([(D(60), h * 0.44, 0.1), (D(24), h * 0.64, 0.54), (D(7), h - 25, 1.06),
                  (6, h - 4, 1.05), (27, H(4), 0.96), (w * 0.26, H(7 + turn), 0.65),
                  (w * (L ? 0.39 : 0.48), H(L ? 2 : 10), 0.46), (w * (L ? 0.49 : 0.63), H(5), 0.02)],
                 s, 1.08, 0, true)
            flow([(D(21), h - 54, 0.05), (D(10), h - 16, 0.58), (7, H(2), 0.75), (35, H(12), 0.52),
                  (60, H(13 + turn * 2), 0.41), (76, H(6), 0.19), (69, H(3), 0.01)], s, 0.84, 0.21, false)
            let z: Double = L ? 0.38 : 0.28
            let lift: Double = L ? 18 : 11
            flow([(D(59), L ? -55 : -27, 0.06), (D(14), -12, 0.44), (8, 2, 0.94), (26, -3, 0.78),
                  (w * z * 0.72, -lift - turn * 2, 0.44), (w * z, -7, 0.32), (w * z - 5, -3, 0.01)],
                 s, 1, 0.12, true)
            flow([(D(26), -17, 0.04), (D(3), 9, 0.72), (D(3), 30, 0.63), (D(10), h * 0.34, 0.36),
                  (D(4), h * 0.41, 0.04)], s, 0.84, 0.19, false)
            if !small {
                flow([(D(37), h * 0.74, 0.09), (D(18), h * 0.65, 0.36), (D(9), h * 0.45, 0.45),
                      (D(5), h * 0.33, 0.22), (D(8), h * 0.31, 0)], s, 0.95, 0.14, false)
            }
        }
        grid.paint(in: context, time: reduceMotion ? 0 : elapsed, level: level)
    }

    private func smooth(_ value: Double) -> Double {
        let x = VantaMath.clamp(value)
        return x * x * (3 - 2 * x)
    }
}

extension View {
    func vantaCrown(openedAt: Date, small: Bool = false, level: Double = 0.78) -> some View {
        overlay(VantaCrown(openedAt: openedAt, small: small, level: level))
    }
}
