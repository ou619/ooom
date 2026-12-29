import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

// V6 负重换握（VANTA-chart.html 4700 行起）与 embrace() 输入框分支 0 到 2（4940 行起）。
// The V6 sample composer is input/base/composer/1: ranks [14.20,49.67,90.65],
// so branch 0 and branch 1 are visible while branch 2 stays out. [未实跑]

private final class VantaLimb {
    let id: Int
    let variant: Double
    var pad = 0.0, shape = 0.0, last = 0.0, x = 0.0, y = 0.0
    var prior: Double?
    var remaining: [Double] = []
    var room: ((Double) -> Bool)?

    init(id: Int) {
        self.id = id
        variant = VantaGripEngine.noise(id * 479)
    }
}

private final class VantaMove {
    let limb: VantaLimb
    let peer: VantaLimb?
    let touch: CGPoint?
    let from: Double, to: Double, startCurve: Double, endCurve: Double, duration: Double
    var current: Double, curve: Double, start: Double, seen: Double

    init(limb: VantaLimb, peer: VantaLimb?, touch: CGPoint?, to: Double, now: Double) {
        self.limb = limb
        self.peer = peer
        self.touch = touch
        self.to = to
        from = limb.pad
        current = limb.pad
        startCurve = limb.shape
        curve = limb.shape
        endCurve = Double.random(in: -1...1)
        duration = touch == nil ? 2.32 : 0.76
        start = now
        seen = now
    }
}

private struct VantaHold {
    var pos = 0.0, lift = 0.0, bend = 0.0, shape = 0.0, seat = 0.0, sag = 0.0, catching = 0.0
    var touch: CGPoint?
}

private struct VantaKnot {
    let u: Double, v: Double, z: Double
    let lock: Double?

    init(_ u: Double, _ v: Double, _ z: Double, _ lock: Double? = nil) {
        self.u = u
        self.v = v
        self.z = z
        self.lock = lock
    }
}

final class VantaGripEngine {
    static let margin: CGFloat = 64
    private static let stops: [Double] = [-0.97, -0.76, -0.5, -0.23, 0, 0.24, 0.53, 0.77, 0.98]

    private let born = Date()
    // The native composer is the V6 `input/base/composer/1` surface. Its
    // element-derived seed and the same seat range as the sample's embrace()
    // branch set are fixed, so the resting long-strand silhouette does not drift.
    private let limbs = (145...156).map { VantaLimb(id: $0) }
    private var active: VantaMove?
    private var previous = 0
    private var next = 0.0
    private var now = 0.0
    private var holdUntil = 0.0
    private var paused = false
    private var recent: [CGPoint] = []
    private var lastTap: (limb: VantaLimb, point: CGPoint, time: Double)?
    private var traces: [(limb: VantaLimb, point: CGPoint)] = []
    /// Called when a tap moves a strand.
    var boost: (() -> Void)?
    var holes: [CGRect] = []

    static func noise(_ n: Int) -> Double {
        var h = UInt32(truncatingIfNeeded: n)
        h = (h ^ (h >> 16)) &* 0x45d9f3b
        h = (h ^ (h >> 16)) &* 0x45d9f3b
        return Double(h ^ (h >> 16)) / 4294967296
    }

    private func smooth(_ value: Double) -> Double {
        let x = VantaMath.clamp(value)
        return x * x * (3 - 2 * x)
    }

    private func delay() -> Double { Double.random(in: 12..<28) }

    // MARK: 调度

    func scrolled() { holdUntil = now + 0.26 }

    func tap(_ point: CGPoint) {
        var best: VantaLimb?
        var distance = 26.0 * 26.0
        for trace in traces {
            let dx = Double(point.x - trace.point.x), dy = Double(point.y - trace.point.y)
            let d = dx * dx + dy * dy
            if d < distance {
                distance = d
                best = trace.limb
            }
        }
        if let last = lastTap, now - last.time <= 2.4,
           hypot(point.x - last.point.x, point.y - last.point.y) < 9 {
            best = last.limb
        }
        guard let limb = best, reach(limb, touch: point) else { return }
        lastTap = (limb, point, now)
        boost?()
    }

    private func cancel() {
        if let move = active {
            move.limb.pad = move.current
            move.limb.shape = move.curve
        }
        active = nil
    }

    private func advance(_ time: Double) {
        if now == time && next > 0 { return }
        let dt = max(0, time - now)
        now = time
        if next == 0 { next = time + delay() }
        paused = holdUntil > time || VantaSendMotion.shared.isPlaying || VantaUndercurrent.shared.isPlaying
        // 离屏或切后台后回来，间隔不算进去。
        if paused || dt > 0.5 {
            next += dt
            active?.start += dt
            active?.seen += dt
        }
        guard let move = active else { return }
        if time - move.seen > 0.42 {
            cancel()
        } else if time >= move.start + move.duration {
            move.limb.pad = move.to
            move.limb.shape = move.endCurve
            active = nil
        }
    }

    private func choose(_ limb: VantaLimb) -> Double? {
        func allowed(_ p: Double) -> Bool {
            abs(p - limb.last) > 0.38 && p != limb.prior && (limb.room?(p) ?? true)
        }
        var free = limb.remaining.filter(allowed)
        if free.isEmpty {
            limb.remaining = Self.stops
            free = limb.remaining.filter(allowed)
        }
        guard let to = free.randomElement() else { return nil }
        limb.remaining.removeAll { $0 == to }
        limb.prior = limb.last
        limb.last = to
        return to
    }

    @discardableResult
    private func reach(_ limb: VantaLimb, touch: CGPoint?) -> Bool {
        guard let to = choose(limb) else { return false }
        cancel()
        var peer: VantaLimb?
        if touch == nil {
            var distance = 146.0 * 146.0
            for other in limbs where other !== limb && other.room != nil {
                let d = pow(limb.x - other.x, 2) + pow(limb.y - other.y, 2)
                if d < distance {
                    distance = d
                    peer = other
                }
            }
            recent = Array(([CGPoint(x: limb.x, y: limb.y)] + recent).prefix(2))
        }
        active = VantaMove(limb: limb, peer: peer, touch: touch, to: to, now: now)
        previous = limb.id
        next = now + delay()
        return true
    }

    private func auto() {
        guard !paused, active == nil, now >= next else { return }
        func rank(_ limb: VantaLimb) -> Double {
            let index = recent.firstIndex { hypot(Double($0.x) - limb.x, Double($0.y) - limb.y) < 73 }
            let base = index.map { Double($0 * 2) } ?? 4
            return base + 1 + Double.random(in: 0..<0.45)
        }
        let drawn = limbs.filter { $0.id != previous && $0.room != nil }
        let order = drawn.map { (rank($0), $0) }.sorted { $0.0 > $1.0 }
        for item in order where reach(item.1, touch: nil) { return }
        next = now + 1
    }

    private func hold(_ limb: VantaLimb) -> VantaHold {
        var h = VantaHold()
        h.pos = limb.pad
        h.shape = limb.shape
        guard let a = active, limb === a.limb || limb === a.peer else { return h }
        let f = VantaMath.clamp((now - a.start) / a.duration)
        if limb === a.peer {
            h.catching = smooth((f - 0.14) / 0.21) * (1 - smooth((f - 0.72) / 0.28))
            return h
        }
        a.seen = now
        h.sag = smooth(f / 0.21) * (1 - smooth((f - 0.26) / 0.22))
        let lift = smooth((f - 0.28) / 0.22) * (1 - smooth((f - 0.62) / 0.29))
        let transfer = smooth((f - 0.35) / 0.52)
        h.seat = pow(sin(Double.pi * smooth((f - 0.76) / 0.24)), 2)
        a.current = a.from + (a.to - a.from) * transfer
        a.curve = a.startCurve + (a.endCurve - a.startCurve) * transfer
        let direction: Double = a.to > a.from ? 1 : -1
        h.pos = a.current
        h.lift = lift * 0.72
        h.bend = direction * sin(2 * Double.pi * f) * lift
        h.shape = a.curve
        h.touch = a.touch
        return h
    }

    // MARK: 绘制

    /// 算好避让、还没落笔的丝格；尺寸或避让框变了才重算。
    private var blank: (size: CGSize, holes: [CGRect], grid: VantaSilkLattice)?

    private func lattice(_ size: CGSize) -> VantaSilkLattice {
        if let cache = blank, cache.size == size, cache.holes == holes { return cache.grid }
        var grid = VantaSilkLattice(size: size)
        grid.protect(holes)
        blank = (size, holes, grid)
        return grid
    }

    /// box 是输入框在画布内的矩形，global 是它在屏幕上的位置。
    func render(_ context: GraphicsContext, size: CGSize, box: CGRect, global: CGRect,
                screen: CGSize, date: Date, still: Bool) {
        let elapsed = date.timeIntervalSince(born)
        if still {
            cancel()
        } else {
            advance(elapsed)
            auto()
        }
        traces.removeAll(keepingCapacity: true)
        limbs.forEach { $0.room = nil }
        var grid = lattice(size)
        let time = still ? 0 : elapsed * 0.66
        embrace(&grid, box: box, global: global, screen: screen, time: time)
        grid.paint(in: context, time: time)
    }

    private func embrace(_ grid: inout VantaSilkLattice, box r: CGRect, global: CGRect,
                         screen: CGSize, time: Double) {
        let w = Double(r.width), h = Double(r.height)
        let seed = 14.415726039558649
        let length = min(w * 0.46, 262), depth = min(h * 0.47, 135)
        let out = -1.0, root = 2.0, arm = 0.94

        for i in 0..<4 {
            let sx: Double = i % 2 == 1 ? -1 : 1
            let sy: Double = i < 2 ? 1 : -1
            let x = Double(sx > 0 ? r.minX : r.maxX)
            let y = Double(sy > 0 ? r.minY : r.maxY)
            let freeX = Double(sx > 0 ? global.minX : screen.width - global.maxX)
            let freeY = Double(sy > 0 ? global.minY : screen.height - global.maxY)
            func fit(_ z: Double, _ free: Double) -> Double { z < 0 ? -free * tanh(-z / max(1, free)) : z }
            func place(_ u: Double, _ v: Double, _ z: Double) -> SIMD3<Double> {
                SIMD3(x + sx * fit(u, freeX), y + sy * fit(v, freeY), z)
            }

            let phase = seed + Double(i) * 5.42 + limbs[i].variant * 3.5
            let start = -min(58, w * 0.16) * (0.78 + 0.21 * cos(phase * 1.43))
            let corner = i == 0 || i == 3, side = i == 0 || i == 2

            func finger(_ branch: Int, _ path: [VantaKnot], _ along: Bool,
                        _ weight: Double, _ thickness: Double, _ room: Double) {
                let primary = (corner && (branch == 0 || (branch == 1 && h > 63) || (branch == 2 && side && h > 48)))
                    || (!corner && branch == 1 && h > 63)
                let rank = 100 * Self.noise(Int(floor(seed * 13631)) + i * 103 + branch * 553)
                guard primary, rank < 85 else { return }
                let limb = limbs[i + 4 * branch]
                limb.x = x
                limb.y = y
                let a = phase + Double(branch) * 3.3
                let g = hold(limb)
                let tail = path[path.count - 2]
                limb.room = { value in
                    let lead = (along ? tail.u : tail.v) + value * room * 0.303
                    return lead > 12 && lead < (along ? w : h) - 8
                }
                let slack = sin(time * 0.48 + a), breath = cos(time * 0.21 + a)
                let travel = room * (g.pos * 0.303 + 0.087 * (limb.variant - 0.5))
                let spring = g.lift * 29 + g.bend * 8 - g.seat * 3
                var points: [SIMD3<Double>] = []
                for (index, knot) in path.enumerated() {
                    let f = Double(index) / Double(path.count - 1)
                    let free = knot.lock ?? smooth((f - 0.18) / 0.55)
                    let spread = sin(f * Double.pi)
                    let slip = free * (travel - g.bend * min(19, room * 0.18) - spread * g.lift * room * 0.12)
                    var tug = 0.0
                    if let touch = g.touch {
                        let dx = x + sx * knot.u - Double(touch.x), dy = y + sy * knot.v - Double(touch.y)
                        tug = max(0, 1 - (dx * dx + dy * dy) / 5600) * g.lift
                    }
                    let push = spring * (0.60 + spread * 0.7) + g.shape * spread * 13 + slack * 2.2
                    let bow = out * tug * 9 + out * free * push
                    let load = free * spread * (g.sag * 11 - g.catching * 4.2)
                    let grow = 1 + tug * 0.23 + free * (g.lift * 0.24 + g.seat * 0.21 + g.catching * 0.54)
                    points.append(place(knot.u + (along ? slip : bow),
                                        knot.v + (along ? bow : slip) + sy * load,
                                        knot.z * grow))
                }
                var power = 0.79 + 0.14 * breath + 0.11 * g.lift + 0.09 * g.seat
                power += 0.25 * g.catching - 0.09 * g.sag
                strand(&grid, points, a, weight * power, arm * thickness, time, limb)
            }

            let swing = sin(time * 0.49 + phase), rest = cos(time * 0.18 + phase)
            let span = length * (0.70 + 0.04 * rest), hang = depth * (0.76 + 0.04 * swing)
            let tip = span * (0.67 + 0.035 * swing)
            finger(0, [
                VantaKnot(start, hang * (0.44 + 0.62 * rest), 0.04, 0),
                VantaKnot(start * 0.64, hang * (0.2 + 0.26 * swing), 0.42, 0),
                VantaKnot(start * 0.33, 18, 0.65, 0),
                VantaKnot(4, root + 5, 0.95, 0),
                VantaKnot(min(35, tip * 0.52), root + 3 * rest, 0.74, 0.07),
                VantaKnot(tip * 0.74, out * 9 + 4 * swing, 0.54, 0.41),
                VantaKnot(tip, out * 4, 0.66, 0.75),
                VantaKnot(span * 0.88, root + 2 * swing, 0.57, 1),
                VantaKnot(span, root, 0, 1)
            ], true, 1, 1, length)
            finger(1, [
                VantaKnot(min(68, span), root + 6, 0, 0),
                VantaKnot(17, root, 0.47, 0),
                VantaKnot(root, 9, 0.91, 0),
                VantaKnot(root + 4 * rest, hang * 0.41, 0.67, 0.27),
                VantaKnot(out * 7 + 7 * swing, hang * 0.72, 0.51, 0.64),
                VantaKnot(root, hang, 0.47, 1),
                VantaKnot(root + 6, hang * 1.24, 0, 1)
            ], false, 0.93, 1, depth)
            let arc = out * (14 + 10 * swing)
            finger(2, [
                VantaKnot(start * 0.81, hang * 0.08, 0),
                VantaKnot(start * 0.35, 32, 0.36),
                VantaKnot(9, root, 0.54, 0),
                VantaKnot(tip * 0.53, arc * 0.62, 0.41),
                VantaKnot(tip * 0.9, arc, 0.48),
                VantaKnot(tip + 21, arc * 0.54, 0.32),
                VantaKnot(tip + 9, root + 3, 0.11)
            ], true, 0.82, 0.88, length * 0.74)
        }
    }

    private func strand(_ grid: inout VantaSilkLattice, _ points: [SIMD3<Double>], _ seed: Double,
                        _ power: Double, _ size: Double, _ time: Double, _ limb: VantaLimb) {
        var first = true
        var sample = 0
        for i in 0..<(points.count - 1) {
            let a = points[max(0, i - 1)], b = points[i], c = points[i + 1]
            let d = i + 2 < points.count ? points[i + 2] : c
            let steps = Int(ceil(hypot(b.x - c.x, b.y - c.y) / 2.7)) + 1
            for k in 0..<steps {
                let u = Double(k) / Double(steps)
                let p = (Double(i) + u) / Double(points.count - 1)
                let c1 = c - a
                let c2 = 2 * a - 5 * b + 4 * c - d
                let c3 = 3 * (b - c) + d - a
                let inner = c2 + u * c3
                let q = b + 0.5 * u * (c1 + u * inner)
                let thick = max(0.09, q.z)
                let phase = seed + p * 16
                let sway = sin(phase - time * 0.54) + 0.4 * cos(phase * 2 + time * 0.81)
                let t = 0.77 * size * thick
                let light = 1.04 * power * min(1, thick * 2)
                let px = q.x + sway * t * 2, py = q.y + sway * t * 3
                grid.stamp(px, py, 0.72 + 1.14 * t, light * 1.16)
                if sample % 4 == 0 { traces.append((limb, CGPoint(x: px, y: py))) }
                sample += 1
                if power > 0.45 {
                    grid.thread(px, py, thick * power * 1.04, begin: first)
                    first = false
                }
                if thick < 0.57 { continue }
                for s in [-1.0, 1.0] {
                    let offset = s * t * (7 + 6 * cos(phase * 0.7 + s + time * 0.39))
                    grid.stamp(q.x + offset * sin(phase * 0.52), q.y + offset, 0.65 + 0.48 * t, light * 0.42)
                }
            }
        }
    }
}

// 只旁听触摸：不取消、不拦截其他手势。
private final class VantaGripTouch: UIGestureRecognizer {
    var onTap: ((CGPoint) -> Void)?
    var onMove: (() -> Void)?
    weak var probe: UIView?
    private var origin = CGPoint.zero

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let probe = probe, let touch = touches.first else { return }
        origin = touch.location(in: probe)
        onTap?(origin)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let probe = probe, let touch = touches.first else { return }
        let point = touch.location(in: probe)
        if hypot(point.x - origin.x, point.y - origin.y) > 8 { onMove?() }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }
    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
}

private final class VantaGripProbeView: UIView {
    var engine: VantaGripEngine?
    private var recognizer: VantaGripTouch?

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if let old = recognizer { old.view?.removeGestureRecognizer(old) }
        recognizer = nil
        guard let window = newWindow else { return }
        let touch = VantaGripTouch()
        touch.cancelsTouchesInView = false
        touch.delaysTouchesEnded = false
        touch.probe = self
        touch.onTap = { [weak self] point in
            guard !UIAccessibility.isReduceMotionEnabled else { return }
            self?.engine?.tap(point)
        }
        touch.onMove = { [weak self] in self?.engine?.scrolled() }
        window.addGestureRecognizer(touch)
        recognizer = touch
    }
}

private struct VantaGripProbe: UIViewRepresentable {
    let engine: VantaGripEngine

    func makeUIView(context: Context) -> VantaGripProbeView {
        let view = VantaGripProbeView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.engine = engine
        return view
    }

    func updateUIView(_ view: VantaGripProbeView, context: Context) { view.engine = engine }
}

/// 垫在输入框上的触手层。向外扩 64pt 绘制，不参与布局和点击。
struct VantaGripStrands: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var engine = VantaGripEngine()
    @State private var boosts = 0
    @State private var fast = false
    private let holes: [CGRect]

    init(holes: [CGRect] = []) { self.holes = holes }
    @State private var visible = false

    var body: some View {
        GeometryReader { proxy in
            let margin = VantaGripEngine.margin
            let global = proxy.frame(in: .global)
            let box = CGRect(x: margin, y: margin, width: proxy.size.width, height: proxy.size.height)
            TimelineView(.animation(minimumInterval: fast ? 1.0 / 30 : 0.055,
                                    paused: reduceMotion || !visible || scenePhase != .active || VantaBench.off("composer"))) { timeline in
                Canvas { context, size in
                    engine.holes = holes.map { $0.offsetBy(dx: margin, dy: margin) }
                    engine.render(context, size: size, box: box, global: global,
                                  screen: UIScreen.main.bounds.size, date: timeline.date, still: reduceMotion)
                }
            }
            .background(VantaGripProbe(engine: engine))
            .frame(width: proxy.size.width + margin * 2, height: proxy.size.height + margin * 2)
            .offset(x: -margin, y: -margin)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { visible = true }
        .onDisappear { visible = false; engine.boost = nil }
        .task(id: boosts) {
            engine.boost = { boosts += 1 }
            guard boosts > 0 else { return }
            fast = true
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if !Task.isCancelled { fast = false }
        }
    }
}
