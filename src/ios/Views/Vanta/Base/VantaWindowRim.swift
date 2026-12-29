import SwiftUI

/// V6 window rim: edge silk plus 9 outer tentacles, drawn still.
struct VantaWindowRim: View {
    var body: some View {
        Canvas { context, size in
            Self.draw(context, size)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private struct Knot {
        let u: Double
        let v: Double
        let z: Double
        let lock: Double?
        init(_ u: Double, _ v: Double, _ z: Double, _ lock: Double? = nil) {
            self.u = u
            self.v = v
            self.z = z
            self.lock = lock
        }
    }

    private struct Corner {
        let index: Int
        let x: Double
        let y: Double
        let sx: Double
        let sy: Double
        let phase: Double
    }

    private static let ranks: [[Int]] = [
        [12, 0, 17, 6, 14, 8], [2, 10, 18, 16, 4, 20],
        [3, 11, 19, 15, 5, 21], [13, 1, 22, 7, 23, 9]
    ]

    private static func draw(_ context: GraphicsContext, _ size: CGSize) {
        guard size.width > 80, size.height > 80 else { return }
        var grid = VantaSilkLattice(size: size)
        let w = Double(size.width)
        let h = Double(size.height)
        edge(&grid, w, h)
        let length: Double = min(w * 0.46, 410)
        let depth: Double = min(h * 0.47, 282)
        let seed: Double = VantaSilkLattice.noise(3_125_583_729) * 16  // 样板 window/edge 名字散列
        for i in 0..<4 {
            let sx: Double = i % 2 == 1 ? -1 : 1
            let sy: Double = i < 2 ? 1 : -1
            let variant: Double = limbVariant(i)
            let phase: Double = seed + Double(i) * 5.42 + variant * 3.5
            let c = Corner(index: i, x: sx > 0 ? 0 : w, y: sy > 0 ? 0 : h,
                           sx: sx, sy: sy, phase: phase)
            let swing: Double = sin(phase)
            let rest: Double = cos(phase)
            let span: Double = length * (0.70 + 0.04 * rest)
            let hang: Double = depth * (0.76 + 0.04 * swing)
            let tip: Double = span * (0.67 + 0.035 * swing)
            let start: Double = -42

            let f0: [Knot] = [
                Knot(start, hang * (0.44 + 0.62 * rest), 0.04, 0),
                Knot(start * 0.64, hang * (0.2 + 0.26 * swing), 0.42, 0),
                Knot(start * 0.33, 18, 0.65, 0),
                Knot(4, 7, 0.95, 0),
                Knot(min(35, tip * 0.52), 2 + 3 * rest, 0.74, 0.07),
                Knot(tip * 0.74, 9 + 4 * swing, 0.54, 0.41),
                Knot(tip, 4, 0.66, 0.75),
                Knot(span * 0.88, 2 + 2 * swing, 0.57, 1),
                Knot(span, 2, 0, 1)
            ]
            finger(&grid, c, 0, f0, true, 1, 1, length)

            let f1: [Knot] = [
                Knot(min(68, span), 8, 0, 0),
                Knot(17, 2, 0.47, 0),
                Knot(2, 9, 0.91, 0),
                Knot(2 + 4 * rest, hang * 0.41, 0.67, 0.27),
                Knot(7 + 7 * swing, hang * 0.72, 0.51, 0.64),
                Knot(2, hang, 0.47, 1),
                Knot(8, hang * 1.24, 0, 1)
            ]
            finger(&grid, c, 1, f1, false, 0.93, 1, depth)

            let arc: Double = 14 + 10 * swing
            let f2: [Knot] = [
                Knot(start * 0.81, hang * 0.08, 0),
                Knot(start * 0.35, 32, 0.36),
                Knot(9, 2, 0.54, 0),
                Knot(tip * 0.53, arc * 0.62, 0.41),
                Knot(tip * 0.9, arc, 0.48),
                Knot(tip + 21, arc * 0.54, 0.32),
                Knot(tip + 9, 5, 0.11)
            ]
            finger(&grid, c, 2, f2, true, 0.82, 0.88, length * 0.74)

            let breath: Double = 0.5 + 0.5 * sin(phase * 1.9)
            let reach: Double = min(175, w * 0.14)
            let stretch: Double = reach * (0.69 + 0.18 * breath)
            let offset: Double = hang * 0.56
            let curl: Double = 24 + 18 * sin(phase)
            let f3: [Knot] = [
                Knot(3, 2 + offset, 0.21),
                Knot(20, stretch * 0.18 + offset, 0.64),
                Knot(15 + curl * 0.42, stretch * 0.45 + offset, 0.49),
                Knot(curl, stretch * 0.76 + offset, 0.39),
                Knot(curl + 19, stretch + offset, 0.33),
                Knot(curl + 33 + swing * 6, stretch - 6 + offset, 0.19),
                Knot(curl + 28, stretch - 23 + offset, 0)
            ]
            finger(&grid, c, 3, f3, false, 0.27 + 0.60 * breath, 0.91, reach)

            let f4: [Knot] = [
                Knot(1, -38, 0.25),
                Knot(22, 26, 0.59),
                Knot(5, hang * 0.6, 0.55),
                Knot(32 + 16 * swing, hang, 0.4),
                Knot(11, hang * 1.38, 0.46),
                Knot(4, hang * 1.63, 0.06)
            ]
            finger(&grid, c, 4, f4, false, 0.78, 1, depth * 0.87)

            let f5: [Knot] = [
                Knot(9, 27, 0.22),
                Knot(61, 11, 0.6),
                Knot(span * 0.55, 3, 0.49),
                Knot(span, 15 + 8 * rest, 0.41),
                Knot(span * 1.4, 6, 0.29),
                Knot(span * 1.65, 4, 0)
            ]
            finger(&grid, c, 5, f5, true, 0.81, 1, length)
        }
        grid.paint(in: context, time: 0, level: 0.86)
    }

    /// 样板 window 项占 limb 序号 1 到 24。
    private static func limbVariant(_ i: Int) -> Double {
        VantaSilkLattice.noise((i + 1) * 479)
    }

    private static func smooth(_ t: Double) -> Double {
        let x = min(1, max(0, t))
        return x * x * (3 - 2 * x)
    }

    private static func finger(_ grid: inout VantaSilkLattice, _ c: Corner, _ branch: Int,
                               _ path: [Knot], _ along: Bool, _ weight: Double,
                               _ thickness: Double, _ room: Double) {
        guard ranks[c.index][branch] < 9 else { return }
        let a: Double = c.phase + Double(branch) * 3.3
        let slack: Double = sin(a)
        let travel: Double = room * 0.087 * (limbVariant(c.index + 4 * branch) - 0.5)
        var points: [SIMD3<Double>] = []
        for (index, knot) in path.enumerated() {
            let f: Double = Double(index) / Double(path.count - 1)
            let free: Double = knot.lock ?? smooth((f - 0.18) / 0.55)
            let slip: Double = free * travel
            let bow: Double = free * slack * 2.2
            let u: Double = knot.u + (along ? slip : bow)
            let v: Double = knot.v + (along ? bow : slip)
            points.append(SIMD3(c.x + c.sx * max(0, u), c.y + c.sy * max(0, v), knot.z))
        }
        let power: Double = weight * (0.79 + 0.14 * cos(a))
        strand(&grid, points, a, power, 1.06 * thickness)
    }

    private static func strand(_ grid: inout VantaSilkLattice, _ points: [SIMD3<Double>],
                               _ seed: Double, _ power: Double, _ size: Double) {
        var first = true
        for i in 0..<(points.count - 1) {
            let a = points[max(0, i - 1)]
            let b = points[i]
            let c = points[i + 1]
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
                let px = q.x + sway * t * 2
                let py = q.y + sway * t * 3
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

    /// side -1：丝在矩形内侧（整屏外圈）；1：丝在矩形外侧（弹页边，配合 inset）。
    fileprivate static func edge(_ grid: inout VantaSilkLattice, _ w: Double, _ h: Double,
                                 radius: Double = 8, side: Double = -1, inset: Double = 0,
                                 top: Double = 0) {
        let r: Double = min(radius, w / 3, h / 3)
        let a: Double = w - 2 * r
        let d: Double = h - 2 * r
        let z: Double = Double.pi * r / 2
        let half: Double = a + d + 2 * z
        let total: Double = half * 2
        func point(_ at: Double, _ offset: Double) -> (Double, Double) {
            var s = at.truncatingRemainder(dividingBy: total)
            let flip = s >= half
            if flip { s -= half }
            let x: Double
            let y: Double
            if s < a {
                x = r + s
                y = -offset
            } else if s < a + z {
                let u = (s - a) / r
                x = w - r + sin(u) * (r + offset)
                y = r - cos(u) * (r + offset)
            } else if s < a + z + d {
                x = w + offset
                y = r + s - a - z
            } else {
                let u = (s - a - z - d) / r
                x = w - r + cos(u) * (r + offset)
                y = h - r + sin(u) * (r + offset)
            }
            return flip ? (inset + w - x, top + h - y) : (inset + x, top + y)
        }
        let count = Int(ceil(total / 3.8 * 0.60))
        for i in 0..<count {
            let s: Double = total * Double(i) / Double(count)
            let turn: Double = 6.283 * Double(i) / Double(count)
            let tide: Double = sin(turn * 7) + cos(turn * 13)
            if tide < 0.06 || VantaSilkLattice.noise(i * 31 + 9) < 0.29 { continue }
            let light: Double = (0.31 + 0.1 * tide) * (0.28 + VantaSilkLattice.noise(i * 29 + 43))
            let near = point(s, side * 2.8)
            grid.stamp(near.0, near.1, 0.91, light)
            if tide < 0.96 { continue }
            let far = point(s, side * (6 + 2.7 * tide + sin(s * 0.09) * 3))
            grid.stamp(far.0, far.1, 1.12, light * 0.65)
        }
    }
}

/// 首页、聊天页和全屏页画整屏外圈；弹页（含内推页）只画自己的边。
struct VantaBackdropRim: View {
    @State private var inSheet: Bool?

    var body: some View {
        ZStack {
            if inSheet == true {
                VantaSheetRim()
            } else if inSheet == false {
                VantaWindowRim()
            }
            VantaSheetProbe { inSheet = $0 }
                .allowsHitTesting(false)
        }
    }
}

/// 样板弹页的 panel 项：内收 3 的描边加环抱丝，静止画。
private struct VantaSheetRim: View {
    var body: some View {
        ZStack {
            Canvas { context, size in
                guard size.width > 80, size.height > 80 else { return }
                var grid = VantaSilkLattice(size: size)
                VantaWindowRim.edge(&grid, Double(size.width) - 6, Double(size.height) - 19,
                                    radius: 18, side: 1, inset: 3, top: 16)
                grid.paint(in: context, time: 0)
            }
            // 两角分开给外侧余量：顶上 16，底下 3。
            ForEach([0, 3], id: \.self) { corner in
                VantaEmbrace(seed: 11, corners: [corner], margin: 3, marginY: corner == 0 ? 16 : 3)
            }
            .padding(EdgeInsets(top: 16, leading: 3, bottom: 3, trailing: 3))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct VantaSheetProbe: UIViewRepresentable {
    let report: (Bool) -> Void

    func makeUIView(context: Context) -> VantaSheetProbeView { VantaSheetProbeView() }
    func updateUIView(_ view: VantaSheetProbeView, context: Context) { view.report = report }
}

private final class VantaSheetProbeView: UIView {
    var report: ((Bool) -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        DispatchQueue.main.async { [weak self] in self?.resolve() }
    }

    private func resolve() {
        guard window != nil else { return }
        var next: UIResponder? = self
        while let responder = next, !(responder is UIViewController) { next = responder.next }
        guard var top = next as? UIViewController else {
            report?(false)
            return
        }
        while let parent = top.parent { top = parent }
        let style = top.modalPresentationStyle
        report?(top.presentingViewController != nil && style != .fullScreen && style != .overFullScreen)
    }
}
