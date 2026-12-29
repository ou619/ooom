import SwiftUI

/// V6 呼吸开关：占位 71x30，画布 96x48。
struct VantaBreathSwitch: View {
    @Binding var isOn: Bool
    var label: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var from: Double = 0
    @State private var target: Double?
    @State private var start: Date?
    @State private var visible = false

    private static let rate = 1.52
    private static let cutoff = 0.94

    init(isOn: Binding<Bool>, label: String) {
        _isOn = isOn
        self.label = label
    }

    private var goal: Double { isOn ? 1 : 0 }

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            Color.clear
                .frame(width: 71, height: 30)
                .overlay(artwork.frame(width: 96, height: 48).allowsHitTesting(false))
                .contentShape(Rectangle().size(width: 96, height: 48).offset(x: -12.5, y: -9))
        }
        .buttonStyle(.plain)
        .onAppear {
            visible = true
            target = goal
        }
        .onDisappear {
            visible = false
            start = nil
        }
        .onChange(of: isOn) { value in
            let now = Date()
            let current = progress(at: now, k: 150, d: 22)
            let next: Double = value ? 1 : 0
            from = current
            target = next
            start = (visible && !reduceMotion && scenePhase == .active) ? now : nil
        }
        .onChange(of: reduceMotion) { reduced in
            if reduced { start = nil }
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active { start = nil }
        }
        .task(id: start) {
            guard start != nil else { return }
            let nanos = UInt64(Self.cutoff / Self.rate * 1_000_000_000)
            try? await Task.sleep(nanoseconds: nanos)
            if !Task.isCancelled { start = nil }
        }
        .accessibilityRepresentation { Toggle(label, isOn: $isOn).toggleStyle(.switch) }
    }

    private var artwork: some View {
        TimelineView(.animation(minimumInterval: nil, paused: start == nil)) { timeline in
            Canvas { context, _ in
                var g = context
                g.scaleBy(x: 96.0 / 202.0, y: 96.0 / 202.0)
                g.translateBy(x: 101, y: 50)
                let p = progress(at: timeline.date, k: 150, d: 22)
                let shape = BreathShape(p)
                drawFibers(shape, back: true, date: timeline.date, in: g)
                drawFibers(shape, back: false, date: timeline.date, in: g)
                drawMembrane(shape, in: g)
                drawShell(shape, p: p, in: g)
                drawKnob(shape, p: p, in: g)
            }
        }
    }

    private func progress(at date: Date, k: Double, d: Double) -> Double {
        let end = target ?? goal
        guard let start = start, !reduceMotion else { return end }
        let age = max(0, date.timeIntervalSince(start)) * Self.rate
        if age > Self.cutoff { return end }
        let z = d / 2, w = sqrt(k - z * z)
        return end + (from - end) * exp(-z * age) * (cos(w * age) + z / w * sin(w * age))
    }

    private func glyph(_ ch: String, _ x: Double, _ y: Double, _ angle: Double,
                       _ size: Double, _ alpha: Double, _ tone: (Double, Double, Double),
                       in g: GraphicsContext) {
        let clearing = VantaMath.clamp((hypot(x / 38, (y - 64) / 22) - 0.8) / 0.7)
        let edge = VantaMath.clamp((49 - abs(y)) / 11) * VantaMath.clamp((100 - abs(x)) / 11)
        let a = alpha * clearing * 0.72 * edge
        if a < 0.04 { return }
        let color = VantaPalette.rgb(tone.0, tone.1, tone.2, min(a, 1))
        VantaGlyph.draw(ch, at: CGPoint(x: x, y: y), angle: angle,
                        font: VantaGlyph.menlo(size), color: color, in: g)
    }

    private func lit(_ x: Double, _ y: Double) -> Double {
        var l = hypot(x, y)
        if l == 0 { l = 1 }
        return VantaMath.clamp(0.62 + 0.48 * ((-x * 0.55 - y * 0.83) / l), 0.16, 1)
    }

    private func drawFibers(_ s: BreathShape, back: Bool, date: Date, in g: GraphicsContext) {
        let count = 17
        for side in [-1.0, 1.0] {
            for i in stride(from: back ? 1 : 0, to: count, by: back ? 2 : 1) {
                let u = Double(i) / Double(count - 1) * 2 - 1
                let au = abs(u)
                let k = 88 - au * 52
                let q = progress(at: date, k: k, d: 2 * sqrt(k) * 0.82)
                let seed = Double(i * 97 + (side > 0 ? 4000 : 0) + (back ? 900 : 0))
                let th = u * 1.72
                let nx = side * cos(th), ny = sin(th), radius = s.r + 8
                let x0 = side * s.a + nx * radius, y0 = ny * radius
                let lc = 18 + 10 * au + VantaMath.rnd(seed) * 4
                let reach = 29 + 17 * (1 - au * au) + VantaMath.rnd(seed + 1) * 6
                let lo = reach * (back ? 1.18 : 1) * 0.82
                let cx = x0 + nx * lc * 0.62
                let cy = y0 + ny * lc * 0.62
                let ex = x0 + side * lc * (0.62 - 1.45 * au)
                let ey = y0 + u * lc * 0.62 + ny * 4
                let openCX = x0 + nx * lo * 0.55 + side * 5
                let openCY = y0 + ny * lo * 0.42
                let openEX = x0 + side * lo * (1 - 0.36 * au)
                let openEY = y0 + u * lo * 0.72 + (back ? u * 9 : 0)
                let p1x = VantaMath.lerp(cx, openCX, q), p1y = VantaMath.lerp(cy, openCY, q)
                let p2x = VantaMath.lerp(ex, openEX, q), p2y = VantaMath.lerp(ey, openEY, q)
                func at(_ t: Double) -> (Double, Double) {
                    let m = 1 - t
                    let x = m * m * x0 + 2 * m * t * p1x + t * t * p2x
                    let y = m * m * y0 + 2 * m * t * p1y + t * t * p2y
                    return (x, y)
                }
                let first = hypot(p1x - x0, p1y - y0)
                let second = hypot(p2x - p1x, p2y - p1y)
                let chord = hypot(p2x - x0, p2y - y0)
                let length = (first + second + chord) / 2
                let target: Double = back ? 9 : 12
                let n = max(6, Int(VantaMath.lerp(6, target, VantaMath.clamp(q)).rounded()))
                for j in 0..<n {
                    let t = pow(Double(j) / Double(n), 1.12)
                    let (x, y) = at(t)
                    let (x2, y2) = at(t + 0.01)
                    var angle = atan2(y2 - y, x2 - x)
                    let normal = angle + Double.pi / 2
                    let wave = sin(t * 6.6 + Double(i) * 0.8) * 2.6 * t * VantaMath.clamp(q)
                    let set = t < 0.2 ? "MW8B#&%" : t < 0.48 ? "≡=ξ§+x" : t < 0.74 ? "~-:=;" : "··.':"
                    let ch = VantaGlyph.pick(set, seed + Double(j))
                    if cos(angle) < 0 { angle += Double.pi }
                    var alpha = (0.07 + 0.92 * pow(1 - t, 1.35)) * lit(x, y) * (back ? 0.34 : 1)
                    if !back && j < 3 { alpha *= 1.22 }
                    let tone: (Double, Double, Double) = back ? (133, 140, 135)
                        : t < 0.25 ? (225, 229, 224) : (178, 185, 179)
                    let size = VantaMath.lerp(10.8, 6.8, t) * (back ? 0.88 : 1)
                    glyph(ch, x + cos(normal) * wave, y + sin(normal) * wave, angle, size, alpha, tone, in: g)
                    if length < 50 && Double(j) > Double(n) * 0.8 { break }
                }
                if !back && q > 0.5 && ((side < 0 && i == 4) || (side > 0 && i == 12)) {
                    let (x, y) = at(1.04)
                    let alpha = VantaMath.clamp((q - 0.5) * 2) * 0.85
                    g.fill(circle(x, y, 1.5), with: .color(VantaPalette.gray(222, alpha)))
                }
            }
        }
    }

    private func drawMembrane(_ s: BreathShape, in g: GraphicsContext) {
        let rings: [(gap: Double, size: Double, alpha: Double, step: Double)] = [
            (5.5, 9.4, 0.92, 5.4), (12, 8.2, 0.46, 6.2), (19, 7, 0.2, 8)
        ]
        for (index, ring) in rings.enumerated() {
            let points = s.outline(grow: ring.gap)
            var acc = 0.0
            var n = 0
            for i in points.indices {
                let a = points[i], b = points[(i + 1) % points.count]
                let d = Double(hypot(b.x - a.x, b.y - a.y))
                acc += d
                while acc >= ring.step {
                    acc -= ring.step
                    n += 1
                    let t = VantaMath.clamp(d > 0 ? 1 - acc / d : 0)
                    let x = VantaMath.lerp(Double(a.x), Double(b.x), t)
                    let y = VantaMath.lerp(Double(a.y), Double(b.y), t)
                    var angle = atan2(Double(b.y - a.y), Double(b.x - a.x))
                    if cos(angle) < 0 { angle += Double.pi }
                    let flank = 0.42 + 0.58 * VantaMath.clamp(abs(x) / (s.w / 2))
                    let ch: String
                    if index == 0 {
                        ch = VantaGlyph.pick("8B#&=≡%", Double(n * 3 + 1))
                    } else if index == 1 {
                        ch = VantaGlyph.pick("=~+:-", Double(n * 5 + 2))
                    } else {
                        ch = VantaGlyph.pick("·.:'", Double(n * 7 + 3))
                    }
                    if index > 0 && VantaMath.rnd(Double(n * 11 + index)) < 0.2 { continue }
                    glyph(ch, x, y, angle, ring.size, ring.alpha * flank * lit(x, y), (214, 220, 213), in: g)
                }
            }
        }
    }

    private func drawShell(_ s: BreathShape, p: Double, in g: GraphicsContext) {
        let outer = path(s.outline(grow: 0))
        let h = s.r
        var shadowed = g
        shadowed.addFilter(.shadow(color: .black.opacity(0.95), radius: 3.5, x: 2, y: 4))
        shadowed.fill(outer, with: .color(VantaPalette.rgb(9, 10, 9)))

        var lowered = g
        lowered.translateBy(x: 0, y: 3)
        lowered.fill(outer, with: .color(VantaPalette.rgb(38, 42, 39)))

        let rim = Gradient(stops: [
            .init(color: VantaPalette.rgb(227, 231, 225), location: 0),
            .init(color: VantaPalette.rgb(128, 135, 130), location: 0.22),
            .init(color: VantaPalette.rgb(48, 53, 50), location: 0.62),
            .init(color: VantaPalette.rgb(102, 109, 104), location: 1)
        ])
        g.fill(outer, with: .linearGradient(rim,
            startPoint: CGPoint(x: -s.w * 0.3, y: -h), endPoint: CGPoint(x: s.w * 0.22, y: h)))

        let inner = path(s.outline(grow: -2.6))
        let well = Gradient(stops: [
            .init(color: VantaPalette.rgb(2, 3, 2), location: 0),
            .init(color: p > 0.5 ? VantaPalette.rgb(23, 26, 24) : VantaPalette.rgb(12, 14, 13), location: 0.55),
            .init(color: p > 0.5 ? VantaPalette.rgb(43, 48, 44) : VantaPalette.rgb(24, 27, 25), location: 1)
        ])
        g.fill(inner, with: .linearGradient(well,
            startPoint: CGPoint(x: 0, y: -h), endPoint: CGPoint(x: 0, y: h)))

        var inside = g
        inside.clip(to: inner)
        inside.addFilter(.shadow(color: .black, radius: 1.75, x: 1, y: 2))
        var hole = Path(CGRect(x: -200, y: -100, width: 400, height: 200))
        hole.addPath(inner)
        inside.fill(hole, with: .color(.black), style: FillStyle(eoFill: true))
    }

    private func drawKnob(_ s: BreathShape, p: Double, in g: GraphicsContext) {
        let c = VantaMath.clamp(p, -0.03, 1.03)
        let t = VantaMath.clamp(p)
        let x = VantaMath.lerp(-s.a, s.a, c)
        let r = VantaMath.lerp(14, 20.5, t)

        var shadowed = g
        shadowed.addFilter(.shadow(color: .black.opacity(0.85), radius: 2, x: 1, y: 2))
        shadowed.fill(circle(x, 0, r), with: .color(VantaPalette.rgb(48, 52, 49)))

        func mix(_ a: Double, _ b: Double) -> Double { VantaMath.lerp(a, b, t).rounded() }
        let face = Gradient(stops: [
            .init(color: VantaPalette.rgb(mix(190, 252), mix(196, 253), mix(190, 248)), location: 0),
            .init(color: VantaPalette.rgb(mix(112, 205), mix(118, 210), mix(113, 204)), location: 0.5),
            .init(color: VantaPalette.rgb(mix(52, 112), mix(57, 119), mix(53, 113)), location: 1)
        ])
        g.fill(circle(x, 0, r), with: .linearGradient(face,
            startPoint: CGPoint(x: x - r * 0.6, y: -r), endPoint: CGPoint(x: x + r * 0.5, y: r)))

        let sheen = Gradient(colors: [.black.opacity(0.09), .white.opacity(0.14)])
        g.fill(circle(x, 0, r - 2.5), with: .linearGradient(sheen,
            startPoint: CGPoint(x: x, y: -r), endPoint: CGPoint(x: x, y: r)))

        var groove = g
        groove.translateBy(x: x, y: 0)
        groove.rotate(by: .radians(t * Double.pi / 2))
        let half = VantaMath.lerp(5.5, 7, t)
        let style = StrokeStyle(lineWidth: 2, lineCap: .round)
        for (offset, color) in [(1.2, Color.white.opacity(0.5)), (0.0, VantaPalette.rgb(32, 36, 33))] {
            var line = Path()
            line.move(to: CGPoint(x: -half, y: offset))
            line.addLine(to: CGPoint(x: half, y: offset))
            groove.stroke(line, with: .color(color), style: style)
        }
    }

    private func circle(_ x: Double, _ y: Double, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }

    private func path(_ points: [CGPoint]) -> Path {
        var result = Path()
        result.addLines(points)
        result.closeSubpath()
        return result
    }
}

private struct BreathShape {
    let w: Double
    let r: Double
    let a: Double
    let waist: Double

    init(_ p: Double) {
        w = 84 + 28 * p
        r = (42 + 10 * p) / 2
        a = w / 2 - r
        waist = VantaMath.lerp(7.5, -2.5, p)
    }

    func outline(grow: Double) -> [CGPoint] {
        let radius = r + grow
        func top(_ x: Double) -> Double {
            let c = cos(Double.pi * x / (2 * a))
            return -radius + waist * c * c
        }
        var points: [CGPoint] = []
        for i in 0...24 {
            let x = -a + 2 * a * Double(i) / 24
            points.append(CGPoint(x: x, y: top(x)))
        }
        for i in 1..<24 {
            let t = -Double.pi / 2 + Double.pi * Double(i) / 24
            points.append(CGPoint(x: a + radius * cos(t), y: radius * sin(t)))
        }
        for i in 0...24 {
            let x = a - 2 * a * Double(i) / 24
            points.append(CGPoint(x: x, y: -top(x)))
        }
        for i in 1..<24 {
            let t = Double.pi / 2 + Double.pi * Double(i) / 24
            points.append(CGPoint(x: -a + radius * cos(t), y: radius * sin(t)))
        }
        return points
    }
}
