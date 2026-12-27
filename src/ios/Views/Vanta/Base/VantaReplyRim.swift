import SwiftUI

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

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20,
                                paused: reduceMotion || !visible || scenePhase != .active)) { timeline in
            Canvas { context, size in
                let time: Double = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate * 0.66
                let field = VantaGlyphField(size: size)
                draw(field, size: size, time: time)
                field.paint(context, time: time)
            }
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
        let v: Double = sin(Double(n) * 12.9898) * 43758.5453
        return v - floor(v)
    }

    private func draw(_ field: VantaGlyphField, size: CGSize, time: Double) {
        guard size.width > 40, size.height > 0 else { return }
        let phi: Double = seed * 9.4
        for (i, p) in knots(size).enumerated() {
            let s: Double = Double(i) * 6.1
            let phase: Double = phi + s * 0.043
            let inner: Double = 0.81 * sin(0.092 * s + seed) + 0.27 * sin(time * 0.67 + phase)
            let braid: Double = 0.5 + 0.5 * cos(phase + inner)
            let swell: Double = 0.5 + 0.5 * sin(s * 0.028 + phi + 0.79 * cos(phase) + time * 0.22)
            let knot: Double = braid * braid * (0.44 + 0.56 * swell)
            let grain: Double = noise(i * 67 + Int(seed * 8191))
            if knot < 0.23 || grain < 0.21 { continue }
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
