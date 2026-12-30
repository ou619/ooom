import SwiftUI

/// 基准 tentacle(n,h)：画布宽 56，按列宽横向拉伸。
struct OpenUITentacle: View {
    let index: Int

    var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            var g = context
            g.scaleBy(x: size.width / 56, y: 1)
            Self.draw(g, n: index, h: Double(size.height))
        }
    }

    private static func draw(_ g: GraphicsContext, n: Int, h: Double) {
        let glyphs = Array("VANTAXMWQKZJR0#%*+;:/<>")
        let dir: Double = n % 2 == 0 ? -1 : 1
        let k = Double(n)

        func mid(_ u: Double) -> Double {
            let wave: Double = sin(u * 4.7 + k * 1.7) * 56 * 0.122
            return 28 + wave * sin(Double.pi * u) + dir * u * 3.7
        }
        func px(_ u: Double, _ l: Double) -> Double {
            let spread: Double = l * (2 + 15 * pow(max(0, 1 - u), 0.78))
            let ripple: Double = sin(u * 8 + k + l * 3) * l * 3.5
            return mid(u) + spread + ripple
        }
        func tone(_ a: Double) -> Color {
            VantaPalette.rgb(235, 237, 239, VantaMath.clamp(a))
        }

        for j in 0..<11 {
            let lane = Double(j - 5) / 5
            var path = Path()
            path.move(to: CGPoint(x: px(0, lane), y: h))
            for step in 1...52 {
                let u = Double(step) / 52
                path.addLine(to: CGPoint(x: px(u, lane), y: h - 1 - u * (h - 4)))
            }
            g.stroke(path, with: .color(tone(0.11 - 0.06 * abs(lane))),
                     style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
        }

        var y = h - 3
        var row = 0
        while y > 2 {
            let u = 1 - y / h
            let half: Double = 17 * pow(1 - u, 0.76) + 2.8
            let cols = max(1, Int((half / 2.45).rounded()))
            for col in 0..<cols {
                let lane: Double = cols == 1 ? 0 : Double(col) * 2 / Double(cols - 1) - 1
                let seed: Int = 8243 * row + col * 433 + n * 33331 + 1
                let hash = Int((UInt32(truncatingIfNeeded: seed) &* 2654435761) >> 16)
                var alpha: Double = (0.34 + u * 0.63) * (1 - 0.36 * abs(lane))
                alpha *= 0.8 + Double(hash % 13) / 35
                let mark = Text(verbatim: String(glyphs[hash % glyphs.count]))
                    .font(.system(size: 7.8, weight: .semibold, design: .monospaced))
                    .foregroundColor(tone(alpha))
                g.draw(mark, at: CGPoint(x: px(u, lane), y: y), anchor: .center)
            }
            y -= 6.1
            row += 1
        }

        let fade = GraphicsContext.Shading.linearGradient(
            Gradient(stops: [
                .init(color: tone(0.09), location: 0),
                .init(color: tone(0.48), location: 0.52),
                .init(color: tone(0.99), location: 1)
            ]),
            startPoint: CGPoint(x: 0, y: h), endPoint: .zero)
        let lines: [(side: Double, wide: Double)] = [(1, 0.7), (-1, 0.7), (0, 1.25)]
        for line in lines {
            var path = Path()
            for j in 0...48 {
                let u = Double(j) / 48
                let swing: Double = line.side * sin(u * 9 + k + line.side) * 15 * (1 - u)
                let point = CGPoint(x: mid(u) + swing, y: h - u * (h - 3))
                if j == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            if line.side == 0 {
                let end = mid(1)
                path.addCurve(to: CGPoint(x: end + dir * 8, y: 9),
                              control1: CGPoint(x: end + dir * 3, y: -2),
                              control2: CGPoint(x: end + dir * 10, y: 2))
            }
            g.stroke(path, with: fade, style: StrokeStyle(lineWidth: line.wide, lineCap: .round))
        }
    }
}

/// 基准 OU_FORMS 的控制点，随 time 飘动（抓握按 20 秒一格近似），画在卡片背后。
struct OpenUIStrands: View {
    enum Form { case summary, table, bars }
    let form: Form
    let seed: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    private var time: Double = 0
    private var clock: Double = 0
    private var field: VantaGlyphField?

    init(form: Form, seed: Int) {
        self.form = form
        self.seed = seed
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.055,
                                paused: reduceMotion || !visible || scenePhase != .active || VantaBench.off("cards"))) { timeline in
            Canvas(rendersAsynchronously: !VantaBench.syncCanvas) { context, size in
                let r = CGRect(x: 96, y: 16, width: size.width - 192, height: size.height - 64)
                guard r.width > 0, r.height > 0 else { return }
                var frame = self
                frame.time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate * 0.66
                frame.clock = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                frame.field = VantaGlyphField(size: size)
                frame.paint(context, r)
                // 卡片底面不透明，完全盖在它下面的字不画；四个圆角处照画。
                let face = r.insetBy(dx: 1, dy: 1)
                frame.field?.paint(context, time: frame.time,
                                   hidden: [face.insetBy(dx: 20, dy: 0), face.insetBy(dx: 0, dy: 20)])
                for spine in frame.field?.spines ?? [] { frame.vein(context, spine) }
            }
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .padding(EdgeInsets(top: -16, leading: -96, bottom: -48, trailing: -96))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func p(_ x: Double, _ y: Double, _ z: Double) -> SIMD3<Double> { SIMD3(x, y, z) }

    private func paint(_ g: GraphicsContext, _ r: CGRect) {
        let l = Double(r.minX), rt = Double(r.maxX), t = Double(r.minY)
        let b = Double(r.maxY), w = Double(r.width), h = Double(r.height)
        let base = Double(seed)
        let sides: [Double] = [-1, 1]

        switch form {
        case .summary:
            let anchors: [(f: Double, drop: Double)] = [(0.56, 14), (0.78, 25), (0.95, 40)]
            for (i, a) in anchors.enumerated() {
                let hold = grip(i, of: 3)
                let drop: Double = a.drop + hold.lift * 8
                let x = l + w * a.f
                let sway: Double = sin(time * 0.6 + base + Double(i) * 2) * 5 + hold.pos * 12
                strand(g, [p(x - 76, t - 8, 0.1), p(x - 36, t - 1, 0.75), p(x - 9, t - 7 - hold.lift * 4, 0.95),
                           p(x + sway * 0.3, t + 2, 0.75), p(x + sway, t + drop * 0.6, 0.5),
                           p(x + sway + 5, t + drop, 0.3), p(x + sway - 3, t + drop + 4, 0.05)],
                       seed: base + Double(i) * 2, power: 1, size: 0.95)
            }
            strand(g, [p(l + 34, t - 5, 0.1), p(l + 10, t - 2, 0.7), p(l - 5, t + 9, 0.85),
                       p(l - 7, t + 30, 0.5), p(l - 1, t + 42, 0.05)],
                   seed: base + 9, power: 0.9, size: 0.85)
        case .table:
            for s in sides {
                let x = s < 0 ? l : rt
                for k in 0..<2 {
                    let wide: Double = 6 + grip(s < 0 ? 0 : 1, of: 8).lift * 4
                    var points: [SIMD3<Double>] = []
                    for j in 0...14 {
                        let u = Double(j) / 14
                        let phase: Double = u * Double.pi * 6 + Double(k) * Double.pi + time * 0.35
                        points.append(p(x + sin(phase) * wide, t - 7 + (h + 14) * u,
                                        0.2 + 0.65 * sin(Double.pi * u)))
                    }
                    strand(g, points, seed: base + Double(k) * 3 + s, power: 0.95, size: 0.85)
                }
                let grips: [Double] = [0.22, 0.52, 0.82]
                for (i, f) in grips.enumerated() {
                    let up: Double = grip(2 + i + (s < 0 ? 0 : 3), of: 8).lift
                    let y = t + h * f
                    strand(g, [p(x + s * 3, y - 10, 0.3), p(x - s * 4, y, 0.8),
                               p(x - s * 12, y + 3 + up * 4, 0.45), p(x - s * 13, y + 10, 0.05)],
                           seed: base + Double(i), power: 0.9, size: 0.8)
                }
            }
        case .bars:
            for s in sides {
                let x = s < 0 ? l : rt
                let top: Double = b - h * (s < 0 ? 0.62 : 0.4)
                let hold = grip(s < 0 ? 0 : 1, of: 6)
                let high: Double = top - hold.pos * 14
                strand(g, [p(x - s * 92, b + 24, 0.1), p(x - s * 48, b + 12, 0.95),
                           p(x - s * 14, b + 5, 1.15), p(x + s * 5, b - 8, 1),
                           p(x + s * 6, b - 30 - hold.lift * 6, 0.75), p(x + s * 2, high + 18, 0.5),
                           p(x - s * 7, high, 0.3), p(x - s * 12, high + 8, 0.05)],
                       seed: base + s, power: 1.1, size: 1.1)
                let reach: [Double] = [0.16, 0.32]
                for (i, f) in reach.enumerated() {
                    let up: Double = grip(2 + i + (s < 0 ? 0 : 2), of: 6).lift
                    let end = x - s * w * f
                    strand(g, [p(x - s * 20, b + 9, 0.7),
                               p(x - s * w * f * 0.6, b + 9 + Double(i) * 6, 0.55),
                               p(end, b + 2 - up * 4, 0.4), p(end - s * 6, b - 5, 0.05)],
                           seed: base + Double(i) * 4, power: 0.9, size: 0.8)
                }
            }
        }
    }

    // 基准 V12_06：同一时刻只有一根丝换位置，2.32 秒走完
    private func grip(_ limb: Int, of count: Int) -> (pos: Double, lift: Double) {
        let stops: [Double] = [-0.97, -0.76, -0.5, -0.23, 0, 0.24, 0.53, 0.77, 0.98]
        let slot: Double = 20
        let n = Int(floor(clock / slot))
        let salt = abs(seed % 1000)
        func roll(_ m: Int, _ offset: Int, _ size: Int) -> Int {
            let key = (m % 100_000) * 31 + salt + offset
            return min(size - 1, Int(VantaSilkLattice.noise(key) * Double(size)))
        }
        func ease(_ x: Double) -> Double {
            let c: Double = min(1, max(0, x))
            return c * c * (3 - 2 * c)
        }
        var rest: Double = 0
        for m in stride(from: n - 1, through: n - 24, by: -1) where roll(m, 7, count) == limb {
            rest = stops[roll(m, 13, stops.count)]
            break
        }
        guard clock > 0, roll(n, 7, count) == limb else { return (rest, 0) }
        let wait: Double = VantaSilkLattice.noise((n % 100_000) * 31 + salt + 19) * (slot - 2.32)
        let f: Double = min(1, max(0, (clock - Double(n) * slot - wait) / 2.32))
        let to: Double = stops[roll(n, 13, stops.count)]
        let pos: Double = rest + (to - rest) * ease((f - 0.35) / 0.52)
        let lift: Double = ease((f - 0.28) / 0.22) * (1 - ease((f - 0.62) / 0.29)) * 0.72
        return (pos, lift)
    }

    // Catmull-Rom 插值后沿线撒字母，线宽取自控制点第三个分量
    private func strand(_ g: GraphicsContext, _ pts: [SIMD3<Double>],
                        seed: Double, power: Double, size: Double) {
        guard pts.count > 1 else { return }
        var spine: [SIMD3<Double>] = []
        for i in 0..<(pts.count - 1) {
            let b = pts[i], c = pts[i + 1]
            let a = i > 0 ? pts[i - 1] : b
            let d = i + 2 < pts.count ? pts[i + 2] : c
            let steps = Int(ceil(hypot(b.x - c.x, b.y - c.y) / 2.7)) + 1
            for k in 0..<steps {
                let u = Double(k) / Double(steps)
                let c1: SIMD3<Double> = c - a
                let c2: SIMD3<Double> = 2 * a - 5 * b + 4 * c - d
                let c3: SIMD3<Double> = 3 * (b - c) + d - a
                let inner: SIMD3<Double> = c2 + u * c3
                let q: SIMD3<Double> = b + 0.5 * u * (c1 + u * inner)
                let phase: Double = seed + (Double(i) + u) / Double(pts.count - 1) * 16
                let thick = max(0.09, q.z)
                let amp: Double = 0.77 * size * thick
                let sway: Double = sin(phase - time * 0.54) + 0.4 * cos(phase * 2 + time * 0.81)
                let raw: Double = power * min(1, thick * 2)
                let px: Double = q.x + sway * amp * 2
                let py: Double = q.y + sway * amp * 3
                spine.append(SIMD3(px, py, thick * power))
                field?.stamp(x: px, y: py, radius: 0.72 + 1.14 * amp, light: raw * 1.16)
                if thick >= 0.57 {
                    for side: Double in [-1.0, 1.0] {
                        let wave: Double = cos(phase * 0.7 + side + time * 0.39)
                        let off: Double = side * amp * (7 + 6 * wave)
                        field?.stamp(x: q.x + off * sin(phase * 0.52), y: q.y + off,
                                     radius: 0.65 + 0.48 * amp, light: raw * 0.42)
                    }
                }
            }
        }
        if power > 0.45 { field?.spines.append(spine) }
    }

    // 基准 flushVeins：沿缠丝的两条渐细实心带，z 为粗细权重
    private func vein(_ g: GraphicsContext, _ spine: [SIMD3<Double>]) {
        for run in spine.split(whereSeparator: { $0.z <= 0.08 }) where run.count > 3 {
            let v = Array(run)
            let n = v.count
            for side in 0..<2 {
                var path = Path()
                for s in 0..<2 {
                    for step in 0..<n {
                        let k = s == 1 ? n - 1 - step : step
                        let c = v[k]
                        let a = v[max(0, k - 1)]
                        let b = v[min(n - 1, k + 1)]
                        let du: Double = b.x - a.x
                        let dv: Double = b.y - a.y
                        let edge: Double = min(1.0, Double(k) / 4, Double(n - k - 1) / 4)
                        let shift: Double = side == 1 ? 3.7 * sin(Double(k) * 0.09) * c.z : 0
                        let half: Double = c.z * edge * (side == 1 ? 0.42 : 1.12)
                        let d: Double = (shift + (s == 1 ? -half : half)) / max(0.1, hypot(du, dv))
                        let point = CGPoint(x: c.x - dv * d, y: c.y + du * d)
                        if s == 0 && step == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    }
                }
                path.closeSubpath()
                let ink = Color(red: 235.0 / 255, green: 237.0 / 255, blue: 242.0 / 255)
                g.fill(path, with: .color(ink.opacity(side == 1 ? 0.42 : 0.61)))
            }
        }
    }
}
