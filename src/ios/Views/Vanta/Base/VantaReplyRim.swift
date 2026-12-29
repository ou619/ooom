import SwiftUI

/// 读这格在窗口里的实时位置；UIKit 滚动时 SwiftUI 的 frame(in: .global) 不保证刷新。
private final class VantaCellSpot {
    weak var view: UIView?

    /// 本格坐标里要画的纵向范围（可见区上下各多一屏）；拿不到位置时为 nil，整格照画。
    @MainActor func band() -> ClosedRange<Double>? {
        guard let view, let window = view.window else { return nil }
        let top = Double(view.convert(view.bounds, to: nil).minY)
        let screen = Double(window.bounds.height)
        return (-top - screen)...(-top + 2 * screen)
    }
}

private struct VantaCellProbe: UIViewRepresentable {
    let spot: VantaCellSpot

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        spot.view = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { spot.view = view }
}

/// V6 filmRim 的分格版：一条回复由多个单元格拼成，每格只画自己那段边。
struct VantaReplyRim: View {
    enum Part { case top, middle, bottom, whole }
    private struct Knot { let x: Double; let y: Double; let nx: Double; let ny: Double }

    private let part: Part
    private let seed: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false

    init(part: Part, id: UUID) {
        self.part = part
        self.seed = Double(id.uuid.0) / 16.0
    }

    @State private var spot = VantaCellSpot()

    var body: some View {
        let paused = reduceMotion || !visible || scenePhase != .active || VantaBench.off("reply")
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: paused)) { timeline in
            // 暂停时不会重画，只画一部分会在滚动后缺丝。
            let band = paused ? nil : spot.band()
            let time: Double = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate * 0.66
            if part == .middle {
                middleStrips(time: time, band: band)
            } else {
                Canvas(rendersAsynchronously: true) { context, size in
                    let field = VantaGlyphField(size: size)
                    draw(field, size: size, time: time, band: band)
                    field.paint(context, time: time)
                }
            }
        }
        .background(VantaCellProbe(spot: spot))
        .background {
            // 整条回复只有一格：框与丝结一致（左右 8，上 3，下 4）。
            if part == .whole {
                GeometryReader { proxy in
                    let s = proxy.size
                    VantaArmSlice(seed: seed, box: CGRect(x: 8, y: 3, width: s.width - 16, height: s.height - 7), size: s)
                }
            }
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// 中段格子只有左右两道边：画两条窄画布，节点、选字和浓淡仍按整格算。
    private func middleStrips(time: Double, band: ClosedRange<Double>?) -> some View {
        GeometryReader { proxy in
            let full = proxy.size
            let dx: Double = VantaSilkLattice.dx
            let fullCols = max(0, Int(ceil(Double(full.width) / dx)))
            // 右条起点对齐整格字格。
            let rightCol = max(0, Int(floor((Double(full.width) - 48) / dx)))
            let rightX = CGFloat(Double(rightCol) * dx)
            ZStack(alignment: .topLeading) {
                strip(full: full, width: min(50, full.width), firstCol: 0, fullCols: fullCols,
                      side: -1, time: time, band: band)
                strip(full: full, width: max(0, full.width - rightX), firstCol: rightCol, fullCols: fullCols,
                      side: 1, time: time, band: band)
                    .offset(x: rightX)
            }
        }
    }

    private func strip(full: CGSize, width: CGFloat, firstCol: Int, fullCols: Int, side: Double,
                       time: Double, band: ClosedRange<Double>?) -> some View {
        Canvas(rendersAsynchronously: true) { context, size in
            let field = VantaGlyphField(size: size, firstCol: firstCol, fullCols: fullCols)
            draw(field, size: full, time: time, band: band, side: side)
            field.paint(context, time: time)
        }
        .frame(width: width, height: full.height)
    }

    private func knots(_ size: CGSize) -> [Knot] {
        let l: Double = 8
        let rt: Double = Double(size.width) - 8
        let h: Double = Double(size.height)
        let hasTop = part == .top || part == .whole
        let hasBottom = part == .bottom || part == .whole
        let r: Double = 12
        let t: Double = 3
        let b: Double = h - 4
        let y0: Double = hasTop ? t + r : 0
        let y1: Double = hasBottom ? b - r : h
        var out: [Knot] = []
        for y in stride(from: y0, to: max(y0, y1), by: 6.1) {
            out.append(Knot(x: l, y: y, nx: -1, ny: 0))
            out.append(Knot(x: rt, y: y, nx: 1, ny: 0))
        }
        func arc(_ cx: Double, _ cy: Double, _ from: Double) {
            for k in 0..<4 {
                let a: Double = from + Double(k) / 3 * Double.pi / 2
                out.append(Knot(x: cx + r * cos(a), y: cy + r * sin(a), nx: cos(a), ny: sin(a)))
            }
        }
        func flat(_ y: Double, _ ny: Double) {
            for x in stride(from: l + r, to: max(l + r, rt - r), by: 6.1) {
                out.append(Knot(x: x, y: y, nx: 0, ny: ny))
            }
        }
        if hasTop {
            arc(l + r, t + r, Double.pi)
            flat(t, -1)
            arc(rt - r, t + r, Double.pi * 1.5)
        }
        if hasBottom {
            arc(l + r, b - r, Double.pi / 2)
            flat(b, 1)
            arc(rt - r, b - r, 0)
        }
        return out
    }

    private func noise(_ n: Int) -> Double {
        VantaSilkLattice.noise(n)
    }

    private func draw(_ field: VantaGlyphField, size: CGSize, time: Double, band: ClosedRange<Double>?,
                      side: Double? = nil) {
        guard size.width > 40, size.height > 0 else { return }
        let phi: Double = seed * 9.4
        for (i, p) in knots(size).enumerated() {
            if let band, !band.contains(p.y) { continue }
            // 中段格子左右分画：只跳过另一侧，序号 i 不变，噪声与原来一致。
            if let side, p.nx != side { continue }
            let s: Double = Double(i) * 6.1
            let phase: Double = phi + s * 0.043
            let inner: Double = 0.81 * sin(0.092 * s + seed) + 0.27 * sin(time * 0.67 + phase)
            let braid: Double = 0.5 + 0.5 * cos(phase + inner)
            let swell: Double = 0.5 + 0.5 * sin(s * 0.028 + phi + 0.79 * cos(phase) + time * 0.22)
            let knot: Double = braid * braid * (0.44 + 0.56 * swell)
            let grain: Double = noise(i * 67 + Int(seed * 8191))
            let keep: Double = noise(i * 317 + Int(seed * 873))
            if knot < 0.23 || grain < 0.21 || keep >= 0.6 { continue }
            let twist: Double = sin(phase * 1.23 + sin(time * 0.59 + seed)) + 0.63 * cos(s * 0.11 - time * 0.36 + phi)
            let wave: Double = 0.5 + 0.5 * cos(s * 0.034 + phi - time * 1.16 + sin(phase) * 0.74)
            let bud: Double = 0.63 * pow(wave, 5)
            let body: Double = 0.16 + 0.78 * knot + 0.12 * swell + 0.29 * bud
            let weight: Double = 0.916 * body * (0.51 + 0.54 * grain)
            stamp(field, p, offset: twist * 1.65, radius: 1.08 + 0.34 * knot, light: weight)
            if knot < 0.61 || grain < 0.55 { continue }
            let spread: Double = 3.8 + 5.9 * knot
            stamp(field, p, offset: spread + 2.6 * twist, radius: 0.79 + 0.56 * knot, light: weight * 0.84)
            stamp(field, p, offset: -spread + 2.6 * twist, radius: 0.79 + 0.56 * knot, light: weight * 0.52)
        }
    }

    private func stamp(_ field: VantaGlyphField, _ p: Knot, offset: Double, radius: Double, light: Double) {
        field.stamp(x: p.x + p.nx * offset, y: p.y + p.ny * offset, radius: radius, light: light)
    }
}

/// V6 embrace() for non-input surfaces, drawn still: top-left and bottom-right.
struct VantaEmbrace: View {
    let seed: Int
    var small = false
    var holes: [CGRect] = []
    /// 框外文字：只淡字符。
    var ink: [CGRect] = []
    var corners = [0, 3]
    var margin: Double? = nil
    var marginY: Double? = nil
    /// 右下角的横向余量；空则同 margin。
    var marginRight: Double? = nil
    private static let pad: CGFloat = 24

    var body: some View {
        GeometryReader { proxy in
            let global = margin == nil ? proxy.frame(in: .global) : CGRect(origin: .zero, size: proxy.size)
            Canvas { context, size in
                var grid = VantaSilkLattice(size: size)
                grid.protect(holes.map { $0.offsetBy(dx: Self.pad, dy: Self.pad) },
                             ink: ink.map { $0.offsetBy(dx: Self.pad, dy: Self.pad) })
                if !VantaBench.off("embrace") { draw(&grid, global: global) }
                grid.paint(in: context, time: 0)
            }
            .padding(-Self.pad)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private struct Knot {
        let u: Double, v: Double, z: Double
        let lock: Double?
        init(_ u: Double, _ v: Double, _ z: Double, _ lock: Double? = nil) {
            self.u = u
            self.v = v
            self.z = z
            self.lock = lock
        }
    }

    private func draw(_ grid: inout VantaSilkLattice, global: CGRect) {
        let w = Double(global.width), h = Double(global.height)
        guard w > 40, h > 20 else { return }
        let screen = UIScreen.main.bounds.size
        let pad = Double(Self.pad)
        let base: Double = VantaSilkLattice.noise(seed * 977 + 43) * 16
        let length: Double = min(w * 0.46, small ? 157 : 262)
        let depth: Double = min(h * 0.47, small ? 53 : 135)
        let arm: Double = small ? 0.8 : 0.94
        for i in corners {
            let top = i == 0
            let sx: Double = top ? 1 : -1
            let sy: Double = sx
            let x: Double = pad + (top ? 0 : w)
            let y: Double = pad + (top ? 0 : h)
            let freeX: Double = (top ? margin : marginRight ?? margin)
                ?? Double(top ? global.minX : screen.width - global.maxX)
            let freeY: Double = marginY ?? margin ?? Double(top ? global.minY : screen.height - global.maxY)
            let variant: Double = VantaSilkLattice.noise((i + 1) * 479)
            let phase: Double = base + Double(i) * 5.42 + variant * 3.5
            let swing: Double = sin(phase), rest: Double = cos(phase)
            let start: Double = -min(58, w * 0.16) * (0.78 + 0.21 * cos(phase * 1.43))
            let span: Double = length * (0.70 + 0.04 * rest)
            let hang: Double = depth * (0.76 + 0.04 * swing)
            let tip: Double = span * (0.67 + 0.035 * swing)
            let arc: Double = -(14 + 10 * swing)

            func fit(_ z: Double, _ free: Double) -> Double {
                z < 0 ? -free * tanh(-z / max(1, free)) : z
            }
            func finger(_ branch: Int, _ path: [Knot], _ along: Bool,
                        _ weight: Double, _ thickness: Double, _ room: Double) {
                let rank = 100 * VantaSilkLattice.noise(Int(floor(base * 13631)) + i * 103 + branch * 553)
                guard rank < 85 else { return }
                let v: Double = VantaSilkLattice.noise((i + 4 * branch + 1) * 479)
                let a: Double = phase + Double(branch) * 3.3
                let travel: Double = room * 0.087 * (v - 0.5)
                var points: [SIMD3<Double>] = []
                for (n, k) in path.enumerated() {
                    let f = Double(n) / Double(path.count - 1)
                    let t = min(1, max(0, (f - 0.18) / 0.55))
                    let free: Double = k.lock ?? t * t * (3 - 2 * t)
                    let slip: Double = free * travel
                    let bow: Double = -free * sin(a) * 2.2
                    let du: Double = k.u + (along ? slip : bow)
                    let dv: Double = k.v + (along ? bow : slip)
                    points.append(SIMD3(x + sx * fit(du, freeX), y + sy * fit(dv, freeY), k.z))
                }
                strand(&grid, points, a, weight * (0.79 + 0.14 * cos(a)), arm * thickness)
            }

            let first: [Knot] = [
                Knot(start, hang * (0.44 + 0.62 * rest), 0.04, 0),
                Knot(start * 0.64, hang * (0.2 + 0.26 * swing), 0.42, 0),
                Knot(start * 0.33, 18, 0.65, 0),
                Knot(4, 7, 0.95, 0),
                Knot(min(35, tip * 0.52), 2 + 3 * rest, 0.74, 0.07),
                Knot(tip * 0.74, -9 + 4 * swing, 0.54, 0.41),
                Knot(tip, -4, 0.66, 0.75),
                Knot(span * 0.88, 2 + 2 * swing, 0.57, 1),
                Knot(span, 2, 0, 1)
            ]
            finger(0, first, true, 1, 1, length)
            if h > 63 {
                let second: [Knot] = [
                    Knot(min(68, span), 8, 0, 0),
                    Knot(17, 2, 0.47, 0),
                    Knot(2, 9, 0.91, 0),
                    Knot(2 + 4 * rest, hang * 0.41, 0.67, 0.27),
                    Knot(-7 + 7 * swing, hang * 0.72, 0.51, 0.64),
                    Knot(2, hang, 0.47, 1),
                    Knot(8, hang * 1.24, 0, 1)
                ]
                finger(1, second, false, 0.93, 1, depth)
            }
            if top && h > 48 {
                let third: [Knot] = [
                    Knot(start * 0.81, hang * 0.08, 0),
                    Knot(start * 0.35, 32, 0.36),
                    Knot(9, 2, 0.54, 0),
                    Knot(tip * 0.53, arc * 0.62, 0.41),
                    Knot(tip * 0.9, arc, 0.48),
                    Knot(tip + 21, arc * 0.54, 0.32),
                    Knot(tip + 9, 5, 0.11)
                ]
                finger(2, third, true, 0.82, 0.88, length * 0.74)
            }
        }
    }

    fileprivate func strand(_ grid: inout VantaSilkLattice, _ points: [SIMD3<Double>],
                        _ seed: Double, _ power: Double, _ size: Double) {
        var first = true
        for i in 0..<(points.count - 1) {
            let a = points[max(0, i - 1)], b = points[i], c = points[i + 1]
            let d = i + 2 < points.count ? points[i + 2] : c
            let steps = Int(ceil(hypot(b.x - c.x, b.y - c.y) / 2.7)) + 1
            for k in 0..<steps {
                let u = Double(k) / Double(steps)
                let p = (Double(i) + u) / Double(points.count - 1)
                let c1: SIMD3<Double> = c - a
                let c2: SIMD3<Double> = 2 * a - 5 * b + 4 * c - d
                let c3: SIMD3<Double> = 3 * (b - c) + d - a
                let inner: SIMD3<Double> = c2 + u * c3
                let q: SIMD3<Double> = b + 0.5 * u * (c1 + u * inner)
                let thick = max(0.09, q.z)
                let phase = seed + p * 16
                let sway = sin(phase) + 0.4 * cos(phase * 2)
                let t = 0.77 * size * thick
                let light = 1.04 * power * min(1, thick * 2)
                let px = q.x + sway * t * 2, py = q.y + sway * t * 3
                grid.stamp(px, py, 0.72 + 1.14 * t, light * 1.16)
                if power > 0.45 {
                    grid.thread(px, py, thick * power * 1.04, begin: first)
                    first = false
                }
                if thick < 0.57 { continue }
                for s in [-1.0, 1.0] {
                    let offset = s * t * (7 + 6 * cos(phase * 0.7 + s))
                    grid.stamp(q.x + offset * sin(phase * 0.52), q.y + offset, 0.65 + 0.48 * t, light * 0.42)
                }
            }
        }
    }
}

/// 聊天页版：同一套绘制存成位图，滚动时随格子平移。纵向余量固定 200。
struct VantaStillEmbrace: View {
    let seed: Int
    var small = false
    var holes: [CGRect] = []

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .global)
            let left = Double(frame.minX.rounded())
            let right = Double((UIScreen.main.bounds.width - frame.maxX).rounded())
            if left >= 0, right >= 0, frame.width > 40, frame.height > 20 {
                let holeKey = holes.map { "\($0.minX),\($0.minY),\($0.width),\($0.height)" }.joined(separator: ";")
                VantaStill(key: "embrace-\(seed)-\(small)-\(frame.width)x\(frame.height)-\(left),\(right)-\(holeKey)",
                           pad: 24, content:
                    Color.clear
                        .frame(width: frame.width, height: frame.height)
                        .overlay { VantaEmbrace(seed: seed, small: small, holes: holes,
                                                margin: left, marginY: 200, marginRight: right) })
            } else {
                VantaEmbrace(seed: seed, small: small, holes: holes)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct VantaPanelGroup {
    let seed: Int
    let rect: CGRect
    /// 分组键，用来分开记各框的文字避让。
    var key: String = ""
}

/// V6 filmRim long arms around a whole grouped panel, drawn still.
struct VantaGroupArms: View {
    let groups: [VantaPanelGroup]
    var holes: [CGRect] = []
    /// 框外文字：只淡字符。
    var ink: [CGRect] = []

    var body: some View {
        Canvas { context, size in
            var grid = VantaSilkLattice(size: size)
            grid.protect(holes, ink: ink)
            for group in groups { draw(&grid, group) }
            grid.paint(in: context, time: 0)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(_ grid: inout VantaSilkLattice, _ group: VantaPanelGroup) {
        let w = Double(group.rect.width), h = Double(group.rect.height)
        guard w > 40, h > 20 else { return }
        let seed = VantaSilkLattice.noise(group.seed * 977 + 43) * 16
        let r = max(1, min(22, w / 3, h / 3))
        let total = 2 * (w - 2 * r + h - 2 * r + Double.pi * r)
        let small = h < 64
        let amp: Double = 1.36 * 0.79 * (small ? 0.93 : 1)
        let arms = small ? 1 : min(5, max(2, Int(ceil(total / 420))))
        for k in 0..<arms {
            if VantaSilkLattice.noise(k * 771 + Int(seed * 7318)) >= 0.6 { continue }
            let phase: Double = seed * 9.4 + Double(k) * 8.91
            let jitter = VantaSilkLattice.noise(Int(phase * 917))
            let anchor: Double = total * (Double(k) + 0.18 + 0.64 * jitter) / Double(arms)
            let dir: Double = sin(phase) > 0 ? 1 : -1
            let length: Double = min(total * 0.29, small ? 56 : 95)
            let curl: Double = (small ? 7 : 12) * (1 + 0.28 * sin(phase))
            let growth: Double = 0.66 + 0.31 * sin(phase)
            var points: [SIMD3<Double>] = []
            for j in 0...11 {
                let p = Double(j) / 11
                let a = p * growth
                let arc = sin(Double.pi * p)
                let out: Double = sin(a * 6 + phase) * arc * curl + arc * 3
                let at = point(anchor + dir * length * a, out, w, h, r)
                let z: Double = (0.54 + 0.31 * arc) * (1 - p * p * p)
                points.append(SIMD3(Double(group.rect.minX) + at.x, Double(group.rect.minY) + at.y, z))
            }
            VantaEmbrace(seed: group.seed).strand(&grid, points, phase, amp * 1.07, 0.9)
        }
    }

    private func point(_ s: Double, _ off: Double, _ w: Double, _ h: Double, _ r: Double) -> (x: Double, y: Double) {
        let a = w - 2 * r, d = h - 2 * r, z = Double.pi * r / 2
        let half = a + d + 2 * z
        var s = s.truncatingRemainder(dividingBy: 2 * half)
        if s < 0 { s += 2 * half }
        let flip = s >= half
        if flip { s -= half }
        var x = 0.0, y = 0.0
        if s < a {
            x = r + s
            y = -off
        } else if s < a + z {
            let u = (s - a) / r
            x = w - r + sin(u) * (r + off)
            y = r - cos(u) * (r + off)
        } else if s < a + z + d {
            x = w + off
            y = r + s - a - z
        } else {
            let u = (s - a - z - d) / r
            x = w - r + cos(u) * (r + off)
            y = h - r + sin(u) * (r + off)
        }
        return flip ? (w - x, h - y) : (x, y)
    }
}

extension VantaGroupArms {
    struct ReplyArm: Identifiable {
        let id: Int
        let points: [SIMD3<Double>]
        let phase: Double
        let power: Double
        let bounds: CGRect
    }

    /// V6 filmRim 收尾的长须（reply，t=0）：按整条回复的框算，坐标相对框左上角。
    static func replyArms(seed: Double, size: CGSize) -> [ReplyArm] {
        let w = Double(size.width), h = Double(size.height)
        guard w > 40, h > 20 else { return [] }
        let r: Double = max(1, min(12, w / 3, h / 3))
        let total: Double = 2 * (w - 2 * r + h - 2 * r + Double.pi * r)
        let small = h < 64
        let amp: Double = 0.916 * (small ? 0.93 : 1)
        let count = small ? 1 : min(5, max(2, Int(ceil(total / 420))))
        let path = VantaGroupArms(groups: [])
        var out: [ReplyArm] = []
        for k in 0..<count {
            if VantaSilkLattice.noise(k * 771 + Int(seed * 7318)) >= 0.6 { continue }
            let phase: Double = seed * 9.4 + Double(k) * 8.91
            let jitter = VantaSilkLattice.noise(Int(phase * 917))
            let anchor: Double = total * (Double(k) + 0.18 + 0.64 * jitter) / Double(count)
            let dir: Double = sin(phase) > 0 ? 1 : -1
            let length: Double = min(total * 0.29, small ? 56 : 95)
            let curl: Double = (small ? 7 : 12) * (1 + 0.28 * sin(phase))
            let growth: Double = 0.66 + 0.31 * sin(phase)
            var points: [SIMD3<Double>] = []
            var box = CGRect.null
            for j in 0...11 {
                let p = Double(j) / 11
                let a: Double = p * growth
                let arc: Double = sin(Double.pi * p)
                let off: Double = sin(a * 6 + phase) * arc * curl + arc * 3
                let at = path.point(anchor + dir * length * a, off, w, h, r)
                let z: Double = (0.54 + 0.31 * arc) * (1 - p * p * p)
                points.append(SIMD3(at.x, at.y, z))
                box = box.union(CGRect(x: at.x, y: at.y, width: 0, height: 0))
            }
            out.append(ReplyArm(id: k, points: points, phase: phase, power: amp * 1.07,
                                bounds: box.insetBy(dx: -16, dy: -16).integral))
        }
        return out
    }
}

/// 一根长须一张小位图，只画一次；被几格裁切时共用缓存。
struct VantaReplyArmStill: View {
    let arm: VantaGroupArms.ReplyArm
    let key: String

    var body: some View {
        VantaStill(key: key, pad: 0, content:
            Canvas { context, size in
                var grid = VantaSilkLattice(size: size)
                let shift = SIMD3<Double>(Double(arm.bounds.minX), Double(arm.bounds.minY), 0)
                VantaEmbrace(seed: 0).strand(&grid, arm.points.map { $0 - shift }, arm.phase, arm.power, 0.9)
                grid.paint(in: context, time: 0)
            }
            .frame(width: arm.bounds.width, height: arm.bounds.height))
    }
}

final class VantaRimAttributes: UICollectionViewLayoutAttributes {
    var seed = 0
    var corner = 0
    override func copy(with zone: NSZone? = nil) -> Any {
        let c = super.copy(with: zone) as! VantaRimAttributes
        c.seed = seed
        c.corner = corner
        return c
    }
    override func isEqual(_ object: Any?) -> Bool {
        guard let o = object as? VantaRimAttributes else { return false }
        return o.seed == seed && o.corner == corner && super.isEqual(object)
    }
}

/// 装饰层长须存成位图；绘制参数与现画一致（margin 8）。
private struct VantaStillRim: View {
    let seed: Int
    let corners: [Int]

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            if !corners.isEmpty, size.width > 40, size.height > 20 {
                VantaStill(key: "rim-\(seed)-\(corners)-\(size.width)x\(size.height)", pad: 24, content:
                    Color.clear
                        .frame(width: size.width, height: size.height)
                        .overlay { VantaEmbrace(seed: seed, corners: corners, margin: 8) })
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

final class VantaArmAttributes: UICollectionViewLayoutAttributes {
    var seed: Double = 0
    /// 整条回复的框，本格裁切层的局部坐标。
    var box: CGRect = .zero
    override func copy(with zone: NSZone? = nil) -> Any {
        let c = super.copy(with: zone) as! VantaArmAttributes
        c.seed = seed
        c.box = box
        return c
    }
    override func isEqual(_ object: Any?) -> Bool {
        guard let o = object as? VantaArmAttributes else { return false }
        return o.seed == seed && o.box == box && super.isEqual(object)
    }
}

/// 按整条回复算长须，只摆出落在本格的那些，超出部分由装饰层裁掉。
struct VantaArmSlice: View {
    let seed: Double
    let box: CGRect
    let size: CGSize

    var body: some View {
        let slice = CGRect(origin: .zero, size: size)
        let arms = VantaGroupArms.replyArms(seed: seed, size: box.size)
            .filter { $0.bounds.offsetBy(dx: box.minX, dy: box.minY).intersects(slice) }
        Color.clear
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    ForEach(arms) { arm in
                        VantaReplyArmStill(arm: arm, key: "arm-\(seed)-\(arm.id)-\(box.width)x\(box.height)")
                            .frame(width: arm.bounds.width, height: arm.bounds.height)
                            .offset(x: box.minX + arm.bounds.minX, y: box.minY + arm.bounds.minY)
                    }
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

final class VantaArmDecoration: UICollectionReusableView {
    static let kind = "vanta.reply.arms"
    private let host = UIHostingController(rootView: VantaArmSlice(seed: 0, box: .zero, size: .zero))

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = true
        host.view.backgroundColor = .clear
        host.view.frame = bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(host.view)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func apply(_ attributes: UICollectionViewLayoutAttributes) {
        super.apply(attributes)
        guard let a = attributes as? VantaArmAttributes else { return }
        host.rootView = VantaArmSlice(seed: a.seed, box: a.box, size: a.size)
    }
}

/// Reply tentacles behind the cells, so a single cell cannot clip them.
final class VantaRimDecoration: UICollectionReusableView {
    static let kind = "vanta.reply.embrace"
    private let host = UIHostingController(rootView: VantaStillRim(seed: 0, corners: []))

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        host.view.backgroundColor = .clear
        host.view.frame = bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(host.view)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func apply(_ attributes: UICollectionViewLayoutAttributes) {
        super.apply(attributes)
        guard let rim = attributes as? VantaRimAttributes else { return }
        host.rootView = VantaStillRim(seed: rim.seed, corners: [rim.corner])
    }
}
