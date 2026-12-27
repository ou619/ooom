import SwiftUI

/// V6 function bloom 的字母圈：静止长到 0.37（580ms），按下 215ms 长满。
struct VantaBloom: View {
    var pressed: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var from = 0.0
    @State private var goal = 0.37
    @State private var start = Date()
    @State private var began = false
    @State private var settled = false
    @State private var visible = false

    private var duration: Double { goal == 1 ? 0.215 : 0.58 }

    private func growth(at date: Date) -> Double {
        if reduceMotion || settled { return goal }
        let u = VantaMath.clamp(date.timeIntervalSince(start) / duration)
        return from + u * (goal - from)
    }

    var body: some View {
        TimelineView(.animation(paused: reduceMotion || settled || !visible || scenePhase != .active)) { timeline in
            Canvas { context, size in
                var painter = VantaBloomPainter(context: context, size: size)
                painter.paint(growth: growth(at: timeline.date))
            }
        }
        .padding(-12)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            visible = true
            if !began {
                began = true
                start = Date()
            }
        }
        .onDisappear { visible = false }
        .onChange(of: pressed) { down in
            from = growth(at: Date())
            goal = down ? 1 : 0.37
            start = Date()
            settled = false
        }
        .task(id: start) {
            try? await Task.sleep(nanoseconds: UInt64((duration + 0.05) * 1_000_000_000))
            if !Task.isCancelled { settled = true }
        }
    }
}

/// 随机数的取用顺序与样例一致：先底膜，再 72 根毛。
private struct VantaBloomPainter {
    let context: GraphicsContext
    let size: CGSize
    private var seed = 73
    private let radius = 15.0
    private let dense = "VMXZ#W%Y"
    private let mid = "=+/;:~-"
    private let fine = "·:.,"

    init(context: GraphicsContext, size: CGSize) {
        self.context = context
        self.size = size
    }

    private var bw: Double { Double(size.width) - 24 }
    private var bh: Double { Double(size.height) - 24 }
    private var perimeter: Double {
        2 * (bw - 2 * radius) + 2 * (bh - 2 * radius) + 2 * .pi * radius
    }

    private struct Edge {
        let x, y, a, ny, lit: Double
    }

    private mutating func rnd() -> Double {
        seed = (seed * 16807) % 2147483647
        return Double(seed) / 2147483647
    }

    private mutating func pick(_ set: String) -> String {
        let chars = Array(set)
        return String(chars[Int(rnd() * Double(chars.count))])
    }

    private func edge(_ distance: Double, _ d: Double) -> Edge {
        var s = distance.truncatingRemainder(dividingBy: perimeter)
        if s < 0 { s += perimeter }
        let r = radius, hx = bw / 2 - r, hy = bh / 2 - r
        let sw = bw - 2 * r, sh = bh - 2 * r, arc = Double.pi * r / 2
        let lengths = [sw, arc, sh, arc, sw, arc, sh, arc]
        var i = 0
        while i < 7 && s > lengths[i] {
            s -= lengths[i]
            i += 1
        }
        let p: (Double, Double, Double)
        switch i {
        case 0: p = (-hx + s, -hy, -.pi / 2)
        case 1: p = (hx, -hy, -.pi / 2 + s / r)
        case 2: p = (hx, -hy + s, 0)
        case 3: p = (hx, hy, s / r)
        case 4: p = (hx - s, hy, .pi / 2)
        case 5: p = (-hx, hy, .pi / 2 + s / r)
        case 6: p = (-hx, hy - s, .pi)
        default: p = (-hx, -hy, .pi + s / r)
        }
        let nx = cos(p.2), ny = sin(p.2)
        return Edge(x: Double(size.width) / 2 + p.0 + nx * (r + d),
                    y: Double(size.height) / 2 + p.1 + ny * (r + d),
                    a: p.2, ny: ny, lit: max(0, nx * -0.55 + ny * -0.835))
    }

    private func glyph(_ ch: String, _ x: Double, _ y: Double, _ rot: Double,
                       _ fontSize: Double, _ alpha: Double, _ lit: Double) {
        if alpha < 0.015 { return }
        let v = floor(150 + 95 * lit)
        VantaGlyph.draw(ch, at: CGPoint(x: x, y: y), angle: rot,
                        font: VantaGlyph.menlo(fontSize),
                        color: VantaPalette.rgb(v, v + 4, v + 5, VantaMath.clamp(alpha * 0.56)),
                        in: context)
    }

    mutating func paint(growth: Double) {
        guard bw > 2 * radius, bh >= 2 * radius else { return }
        let total = perimeter
        for row in 0..<2 {
            let line = Double(row)
            let d = 5 + line * 3.8 + line * line * 0.25
            var s = line * 2.7
            while s < total {
                let e = edge(s, d + (rnd() - 0.5) * 2.4 + sin(s * 0.045 + line * 0.5) * line * 0.7)
                let under = max(0, e.ny)
                let clump = 0.55 + 0.45 * sin(s * 0.033 - line * 0.42 + 1.3)
                let fade = exp(-line / (1.7 + under * 1.7 + e.lit * 0.8))
                let alpha = fade * (0.12 + 0.4 * e.lit + 0.17 * under) * (0.35 + 0.85 * clump)
                s += 8 + line * 1.8
                if rnd() < line * 0.075 { continue }
                glyph(pick(dense), e.x, e.y + (under > 0 ? 3 : 0), e.a + .pi / 2,
                      9.6 - line * 0.5, alpha, e.lit)
            }
        }
        for i in 0..<72 {
            let s = (Double(i) + rnd() * 0.55) * total / 72
            let e = edge(s, 1.5)
            let lobe = pow(0.5 + 0.5 * sin(s / total * .pi * 14 + 0.8), 2)
            let len = 3 + lobe * 6 + rnd() * 2
            let curl = 0.55 + 0.75 * sin(s / total * .pi * 6) + (rnd() - 0.5) * 0.35
            var x = e.x, y = e.y, a = e.a + (rnd() - 0.5) * 0.25
            var points: [(x: Double, y: Double, a: Double, t: Double, ch: String)] = []
            var l = 0.0
            while l < len {
                let t = l / len
                a += curl * 0.21 * (0.35 + t)
                x += cos(a) * 3.3
                y += sin(a) * 3.3
                if abs(x - Double(size.width) / 2) < bw / 2 && abs(y - Double(size.height) / 2) < bh / 2 { break }
                points.append((x, y, a, t, pick(t < 0.34 ? dense : t < 0.7 ? mid : fine)))
                l += 3.3
            }
            let delay = rnd() * 0.14 + (0.5 - 0.5 * cos(s / total * .pi * 2 - 4)) * 0.18
            var k = VantaMath.clamp((growth - delay) / 0.68)
            k = 1 - pow(1 - k, 3)
            for p in points {
                let age = (k - p.t) * Double(points.count)
                if age <= 0 { break }
                let tip = age < 2 && k < 0.995 ? 0.28 : 0
                glyph(p.ch, p.x, p.y, p.a + (p.t < 0.34 ? .pi / 2 : 0), 7.8 - 3 * p.t,
                      (0.34 + 0.58 * e.lit) * (1 - p.t * 0.6) * VantaMath.clamp(age) + tip,
                      VantaMath.clamp(e.lit + tip * 2))
            }
            if i % 31 == 9, k > 0.98, let p = points.last {
                context.fill(Path(ellipseIn: CGRect(x: p.x - 1.6, y: p.y - 1.6, width: 3.2, height: 3.2)),
                             with: .color(VantaPalette.gray(238)))
            }
        }
    }
}

/// 确认框危险按钮、删除面板删除按钮。
struct VantaDangerButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .circular)
        let down = configuration.isPressed
        return configuration.label
            .font(.body.weight(.semibold))
            .foregroundColor(VantaPalette.gray(250))
            .padding(.horizontal, 7)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(
                shape.fill(LinearGradient(stops: [.init(color: VantaPalette.gray(40), location: 0),
                                                  .init(color: VantaPalette.gray(17), location: 0.74)],
                                          startPoint: UnitPoint(x: 0.4, y: 0), endPoint: UnitPoint(x: 0.6, y: 1)))
                    .shadow(color: VantaPalette.gray(50), radius: 0, x: 0, y: 2)
                    .shadow(color: .black.opacity(0.6), radius: 4.5, x: 0, y: 5)
            )
            .overlay(
                shape.strokeBorder(LinearGradient(stops: [
                    .init(color: .white.opacity(149.0 / 255), location: 0),
                    .init(color: .white.opacity(33.0 / 255), location: 0.35),
                    .init(color: .white.opacity(24.0 / 255), location: 0.68),
                    .init(color: .white.opacity(89.0 / 255), location: 1)
                ], startPoint: UnitPoint(x: 0.1, y: 0), endPoint: UnitPoint(x: 0.9, y: 1)), lineWidth: 1)
            )
            .overlay(VantaBloom(pressed: down))
            .contentShape(shape)
            .brightness(down ? 0.11 : 0)
            .offset(y: down ? 2 : 0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: down)
    }
}
