import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

// V6 牵丝脱离（VANTA-chart.html 6854 行起）。画在窗口覆盖层，不参与布局。[未实跑]

enum VantaAnchorKind: Equatable {
    case composer
    case sendButton
    case bubble(id: AnyHashable, queued: Bool)
}

final class VantaAnchorView: UIView {
    var kind: VantaAnchorKind = .composer {
        didSet { if oldValue != kind { mountedAt = Date() } }
    }
    private(set) var mountedAt = Date()

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            mountedAt = Date()
            VantaSendMotion.shared.anchors.add(self)
        }
    }

    var rectInWindow: CGRect? {
        guard let window = window, bounds.width > 0, bounds.height > 0 else { return nil }
        let own = layer.presentation() ?? layer
        return own.convert(own.bounds, to: window.layer.presentation() ?? window.layer)
    }
}

struct VantaAnchor: UIViewRepresentable {
    let kind: VantaAnchorKind

    func makeUIView(context: Context) -> VantaAnchorView {
        let view = VantaAnchorView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.kind = kind
        return view
    }

    func updateUIView(_ view: VantaAnchorView, context: Context) { view.kind = kind }
}

final class VantaSendPulse: ObservableObject {
    static let shared = VantaSendPulse()
    @Published var scale: CGFloat = 1
}

/// 发送键接线：按下缩放、位置锚点、出丝触发。自己观察 vm，不靠外层重绘。
struct VantaSendHook: ViewModifier {
    @ObservedObject var vm: AIChatViewModel
    @ObservedObject private var pulse = VantaSendPulse.shared

    init(vm: AIChatViewModel) { self.vm = vm }

    func body(content: Content) -> some View {
        content
            .scaleEffect(pulse.scale)
            .background(VantaAnchor(kind: .sendButton))
    }
}

/// 气泡落点锚点。只垫在背景层，不改气泡尺寸；截图渲染时不挂 UIKit 视图。
struct VantaBubbleAnchor: ViewModifier {
    let id: AnyHashable
    let isQueued: Bool
    @Environment(\.chatSnapshotRendering) private var snapshotRendering

    init(id: AnyHashable, isQueued: Bool) { self.id = id; self.isQueued = isQueued }

    func body(content: Content) -> some View {
        content.background {
            if !snapshotRendering {
                VantaAnchor(kind: .bubble(id: id, queued: isQueued))
            }
        }
    }
}

/// 排队消息不出丝，只在 150ms 内从 0.65 回到 1。
struct VantaQueuedFade: ViewModifier {
    let isQueued: Bool
    @State private var opacity = 1.0

    init(isQueued: Bool) { self.isQueued = isQueued }

    func body(content: Content) -> some View {
        content.opacity(opacity).onAppear {
            guard isQueued, VantaSendMotion.shared.isArmed,
                  !UIAccessibility.isReduceMotionEnabled else { return }
            opacity = 0.65
            DispatchQueue.main.async {
                withAnimation(.linear(duration: 0.15)) { opacity = 1 }
            }
        }
    }
}

private final class VantaTouchCancel: UIGestureRecognizer {
    var onTouch: (() -> Void)?
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        onTouch?()
        state = .failed
    }
}

final class VantaSendMotion: NSObject {
    static let shared = VantaSendMotion()
    let anchors = NSHashTable<VantaAnchorView>.weakObjects()

    private var link: CADisplayLink?
    private var overlay: VantaSendOverlay?
    private var touch: VantaTouchCancel?
    private var sentAt = Date.distantPast
    private var armedAt: CFTimeInterval = 0
    private var startedAt: CFTimeInterval?
    private var buttonRect = CGRect.zero

    var isPlaying: Bool { overlay != nil }
    var isArmed: Bool { Date().timeIntervalSince(sentAt) < 1 }

    override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(stop),
            name: UIApplication.willResignActiveNotification, object: nil)
    }

    /// sentAt 是发送时刻，之后挂上的最低一个用户气泡就是落点。
    func trigger(sentAt: Date) {
        stop()
        // 发送键视图复用时，旧时间戳不再出丝。
        guard Date().timeIntervalSince(sentAt) < 3 else { return }
        self.sentAt = sentAt
        guard !UIAccessibility.isReduceMotionEnabled,
              UIApplication.shared.applicationState == .active,
              let button = anchor(.sendButton, in: nil),
              let window = button.window,
              let rect = button.rectInWindow else { return }
        buttonRect = rect
        armedAt = CACurrentMediaTime()

        let view = VantaSendOverlay()
        view.frame = strip(window)
        window.addSubview(view)
        overlay = view

        let cancel = VantaTouchCancel()
        cancel.cancelsTouchesInView = false
        cancel.delaysTouchesEnded = false
        cancel.onTouch = { [weak self] in self?.stop() }
        window.addGestureRecognizer(cancel)
        touch = cancel

        let display = CADisplayLink(target: self, selector: #selector(tick(_:)))
        display.add(to: .main, forMode: .common)
        link = display
    }

    @objc func stop() {
        link?.invalidate()
        link = nil
        overlay?.removeFromSuperview()
        overlay = nil
        if let touch = touch { touch.view?.removeGestureRecognizer(touch) }
        touch = nil
        startedAt = nil
        if VantaSendPulse.shared.scale != 1 { VantaSendPulse.shared.scale = 1 }
    }

    private func strip(_ window: UIWindow) -> CGRect {
        let width = min(152, window.bounds.width)
        return CGRect(x: window.bounds.width - width, y: 0, width: width, height: window.bounds.height)
    }

    private func anchor(_ kind: VantaAnchorKind, in window: UIWindow?) -> VantaAnchorView? {
        anchors.allObjects.first {
            $0.kind == kind && $0.window != nil && (window == nil || $0.window === window)
        }
    }

    private func newestBubble(in window: UIWindow) -> (rect: CGRect, queued: Bool)? {
        var best: (rect: CGRect, queued: Bool)?
        for view in anchors.allObjects where view.window === window && view.mountedAt >= sentAt {
            guard case let .bubble(_, queued) = view.kind, let rect = view.rectInWindow else { continue }
            if best == nil || rect.maxY > best!.rect.maxY { best = (rect, queued) }
        }
        return best
    }

    @objc private func tick(_ display: CADisplayLink) {
        guard let overlay = overlay, let window = overlay.window,
              let source = anchor(.composer, in: window)?.rectInWindow else { return stop() }
        let bubble = newestBubble(in: window)
        if bubble?.queued == true { return stop() }
        let ready = bubble.map { source.minY > $0.rect.maxY + 3 } ?? false
        if startedAt == nil {
            if ready { startedAt = display.timestamp }
            else if display.timestamp - armedAt > 0.4 { return stop() }
            else { return }
        }
        guard ready, let target = bubble?.rect, let started = startedAt else { return stop() }
        let ms = max(0, display.timestamp - started) * 1000
        if ms >= 560 { return stop() }

        if ms < 148 {
            let pressure = ms <= 80 ? VantaSendOverlay.ease(ms / 80) : 1 - VantaSendOverlay.ease((ms - 80) / 68)
            VantaSendPulse.shared.scale = CGFloat(1 - 0.113 * pressure)
        } else if VantaSendPulse.shared.scale != 1 {
            VantaSendPulse.shared.scale = 1
        }
        overlay.frame = strip(window)
        overlay.frameState = (ms, source, target, buttonRect, Double(window.bounds.width))
        overlay.setNeedsDisplay()
    }
}

final class VantaSendOverlay: UIView {
    var frameState: (ms: Double, source: CGRect, target: CGRect, button: CGRect, stage: Double)?

    private let lineColor = UIColor(red: 239 / 255, green: 245 / 255, blue: 1, alpha: 1)
    private let inkColor = UIColor(red: 246 / 255, green: 249 / 255, blue: 1, alpha: 1)
    private let font = UIFont.monospacedSystemFont(ofSize: 8, weight: .semibold)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
    }

    required init?(coder: NSCoder) { nil }

    static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    static func ease(_ x: Double) -> Double {
        let v = clamp(x)
        return v * v * (3 - 2 * v)
    }

    override func draw(_ rect: CGRect) {
        guard let s = frameState, s.ms >= 80, let g = UIGraphicsGetCurrentContext() else { return }
        g.translateBy(x: -frame.minX, y: -frame.minY)
        g.setLineCap(.round)
        g.setLineJoin(.round)

        let ms = s.ms
        let right = Double(s.target.maxX), bottom = Double(s.target.maxY)
        let r = min(Double(s.target.width) / 2, Double(s.target.height) / 2, 18)
        let top = Double(s.source.minY)
        let sx = min(Double(s.source.maxX) - 24,
                     max(Double(s.source.minX) + 30, Double(s.button.maxX) - Double(s.button.width) * 0.43))
        let tx = right - r + r * sin(0.58), ty = bottom - r + r * cos(0.58)
        let far = top - bottom > 212 || abs(tx - sx) > 64
        thread(g, ms, false, sx, top, tx, ty, far, s.stage)
        thread(g, ms, true, sx - 12, top, right - r - 5, bottom, far, s.stage)

        let land = Self.ease((ms - 178) / 65) * (1 - Self.ease((ms - 407) / 153))
        guard land > 0 else { return }
        let give = 1.9 * sin(Double.pi * Self.clamp((ms - 430) / 130))
            + 0.85 * sin(Double.pi * Self.clamp((ms - 270) / 137))
        let path = CGMutablePath()
        path.move(to: CGPoint(x: right - r - 13, y: bottom))
        path.addQuadCurve(to: CGPoint(x: tx, y: ty + give),
                          control: CGPoint(x: right - r, y: bottom + give * 1.35))
        path.addQuadCurve(to: CGPoint(x: right, y: bottom - r - 2),
                          control: CGPoint(x: right, y: bottom - r * 0.34 + give))
        stroke(g, path, 4, 0.09 * land)
        stroke(g, path, 1, 0.72 * land)
        let marks = Array("y:8~K/q3")
        let count = Int(ceil(min(5, r * 0.31)))
        for i in 0..<count {
            let theta = 0.06 + 1.21 * Double(i) / Double(count)
            glyph(g, marks[i % marks.count],
                  right - r + (r + 2) * sin(theta), bottom - r + (r + 2 + give) * cos(theta),
                  0, (0.37 + 0.29 * sin(Double(i) * 4.8)) * land)
        }
    }

    private func stroke(_ g: CGContext, _ path: CGPath, _ width: Double, _ alpha: Double) {
        g.addPath(path)
        g.setLineWidth(CGFloat(width))
        g.setStrokeColor(lineColor.withAlphaComponent(CGFloat(Self.clamp(alpha))).cgColor)
        g.strokePath()
    }

    private func glyph(_ g: CGContext, _ ch: Character, _ x: Double, _ y: Double,
                       _ angle: Double, _ alpha: Double) {
        let text = NSAttributedString(string: String(ch), attributes: [
            .font: font,
            .foregroundColor: inkColor.withAlphaComponent(CGFloat(Self.clamp(alpha)))
        ])
        let size = text.size()
        g.saveGState()
        g.translateBy(x: CGFloat(x), y: CGFloat(y))
        g.rotate(by: CGFloat(angle))
        text.draw(at: CGPoint(x: -size.width / 2, y: -size.height / 2))
        g.restoreGState()
    }

    private func thread(_ g: CGContext, _ ms: Double, _ fine: Bool, _ sx: Double, _ sy: Double,
                        _ tx: Double, _ ty: Double, _ far: Bool, _ stage: Double) {
        let seed = fine ? 3 : 0
        let reach = Self.ease((ms - (fine ? 113 : 80)) / (fine ? 127 : 120))
        let split: Double = fine ? 273 : 331
        let strain = Self.ease((ms - 228) / (split - 228))
        let recoil = Self.ease((ms - split) / (fine ? 102 : 99))
        let snap = Self.ease((ms - split) / (fine ? 59 : 71))
        if reach == 0 || recoil == 1 { return }
        let gap = sy - ty
        let side: Double = fine ? -1 : 1
        let bend = min(1.2, gap / 66) * (1 - 0.54 * strain)
        let length = far ? 33 : hypot(gap, sx - tx)

        func track(_ t: Double, _ distal: Bool) -> CGPoint {
            let f = far ? (distal ? 1 - t : t) : t
            let x = far ? (distal ? tx : sx) : sx + (tx - sx) * Self.ease(f)
            let y = far ? (distal ? ty + t * 18 : sy - t * 31) : sy - gap * f
            let wave = sin(Double.pi * f)
            var offset = wave * ((far ? 8 : min(22, gap * 0.21)) + side * bend * (6 + 5 * cos(Double.pi * f)))
            offset += (far ? 0 : sin(2 * Double.pi * f) * 6 * bend) + side * wave * recoil * 8
            let room = max(3, stage - 7 - x)
            let dx = offset > 0 ? room * tanh(offset / room) : offset
            return CGPoint(x: x + dx, y: y + side * wave * min(3, gap * 0.055))
        }

        func draw(_ a: Double, _ b: Double, _ distal: Bool) {
            if b - a < 0.006 { return }
            let alpha = (fine ? 0.63 : 0.96) * min(1, reach * 3) * (1 - (distal ? snap : recoil) * 0.86)
            let gauge = (fine ? 0.67 : 1.26) * (1 - strain * 0.57)
            let count = max(3, Int(ceil(length * (b - a) / 4)))
            let path = CGMutablePath()
            path.move(to: track(a, distal))
            for n in 1...count { path.addLine(to: track(a + (b - a) * Double(n) / Double(count), distal)) }
            stroke(g, path, gauge * 4.3, 0.105 * alpha)
            stroke(g, path, gauge, 0.83 * alpha)

            let flip = distal && !far
            let root = flip ? b : a, end = flip ? a : b
            let p = track(root, distal)
            let q = track(root + (end - root) * min(0.48, 13 / length), distal)
            g.move(to: CGPoint(x: p.x - 9, y: p.y))
            g.addQuadCurve(to: q, control: p)
            g.addQuadCurve(to: CGPoint(x: p.x + 7, y: p.y), control: CGPoint(x: p.x + 1, y: p.y))
            g.setFillColor(inkColor.withAlphaComponent(CGFloat(alpha * (fine ? 0.24 : 0.45))).cgColor)
            g.fillPath()

            let marks = Array("x2;Y/7:f{V+0^")
            let steps = max(2, Int(ceil(length / (fine ? 9 : 6.2))))
            for i in 0..<steps {
                let n = Double(i)
                let u = (n + 0.32 + 0.12 * sin(4 * n + Double(seed))) / Double(steps)
                if u < a || u > b { continue }
                let point = track(u, distal)
                glyph(g, marks[(i * 5 + seed) % marks.count],
                      Double(point.x) + (2 + sin(n * 2.73)) * side, Double(point.y),
                      0.44 * sin(1.9 * n + Double(seed) + ms * 0.005),
                      alpha * (0.69 + 0.27 * cos(n * 4 + Double(seed))) * (1 - 0.3 * strain))
            }
        }

        if far {
            draw(0, reach * (1 - recoil), false)
            draw(0, Self.ease((reach - 0.47) / 0.53) * (1 - snap), true)
        } else if ms < split {
            draw(0, reach, false)
        } else {
            let neck = fine ? 0.49 : 0.65
            draw(0, neck * (1 - recoil), false)
            draw(neck + (1 - neck) * snap, 1, true)
        }
    }
}
