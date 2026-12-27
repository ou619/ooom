import UIKit

// V6 潜流（VANTA-chart.html 5569、5756、5856 到 6045、6630 行起）。窗口覆盖层，870ms，1050ms 兜底。
// 未移植逐字飞散与重组。[未实跑]

final class VantaUndercurrent: NSObject {
    static let shared = VantaUndercurrent()
    private var view: VantaUndercurrentView?
    private var link: CADisplayLink?
    private var startedAt: CFTimeInterval = 0
    var isPlaying: Bool { view != nil }

    override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(stop),
            name: UIApplication.willResignActiveNotification, object: nil)
    }

    /// 切换前先问能不能播，播不了时调用方保留系统推页。
    func canPlay(wide: Bool) -> Bool {
        guard !UIAccessibility.isReduceMotionEnabled,
              UIApplication.shared.applicationState == .active,
              let window = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene }).flatMap({ $0.windows })
                .first(where: { $0.isKeyWindow }),
              let region = region(window, wide: wide) else { return false }
        return region.width >= 40 && region.height >= 40
    }

    /// 先拍旧页，再执行切换，覆盖层沿字潮前沿把旧页变透明。
    func play(wide: Bool, commit: () -> Void) {
        stop()
        guard !UIAccessibility.isReduceMotionEnabled,
              UIApplication.shared.applicationState == .active,
              let window = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene }).flatMap({ $0.windows })
                .first(where: { $0.isKeyWindow }),
              let region = region(window, wide: wide),
              region.width >= 40, region.height >= 40 else { return commit() }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = min(2, window.screen.scale)
        let old = UIGraphicsImageRenderer(size: region.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds.offsetBy(dx: -region.minX, dy: -region.minY),
                                 afterScreenUpdates: false)
        }
        let panels = bubbles(window, region: region, after: .distantPast)
        let overlay = VantaUndercurrentView(frame: region, old: old, panels: panels)
        overlay.contentScaleFactor = format.scale
        window.addSubview(overlay)
        view = overlay
        let began = Date()
        overlay.newPanels = { [weak self, weak window] in
            guard let self = self, let window = window else { return [] }
            return self.bubbles(window, region: region, after: began)
        }
        commit()
        startedAt = CACurrentMediaTime()
        let display = CADisplayLink(target: self, selector: #selector(tick))
        display.add(to: .main, forMode: .common)
        link = display
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.05) { [weak self, weak overlay] in
            if let overlay = overlay, self?.view === overlay { self?.stop() }
        }
    }

    @objc func stop() {
        link?.invalidate()
        link = nil
        view?.removeFromSuperview()
        view = nil
    }

    @objc private func tick() {
        guard let view = view, view.window != nil else { return stop() }
        let t = (CACurrentMediaTime() - startedAt) / 0.87
        if t >= 1 { return stop() }
        view.ms = t * 2460 * (0.44 + 0.56 * t)
        view.setNeedsDisplay()
    }

    // 宽屏只盖详情列（以输入区定左右边界），侧栏不动。
    private func region(_ window: UIWindow, wide: Bool) -> CGRect? {
        let composer = VantaSendMotion.shared.anchors.allObjects
            .first(where: { $0.kind == .composer && $0.window === window })?.rectInWindow
        if wide && composer == nil { return nil }
        let top = window.safeAreaInsets.top + 44
        let bottom = composer?.minY ?? (window.bounds.height - window.safeAreaInsets.bottom)
        let left = wide ? composer!.minX : 0
        let width = wide ? composer!.width : window.bounds.width
        return CGRect(x: left, y: top, width: width, height: bottom - top)
    }

    private func bubbles(_ window: UIWindow, region: CGRect, after: Date) -> [CGRect] {
        VantaSendMotion.shared.anchors.allObjects.compactMap { anchor -> CGRect? in
            guard case .bubble = anchor.kind, anchor.window === window, anchor.mountedAt >= after,
                  let rect = anchor.rectInWindow else { return nil }
            let part = rect.intersection(region)
            guard !part.isNull, part.width >= 24, part.height >= 12 else { return nil }
            return part.offsetBy(dx: -region.minX, dy: -region.minY)
        }
    }
}

final class VantaUndercurrentView: UIView {
    var ms = 0.0
    var newPanels: (() -> [CGRect])?

    private struct Dust { var i: Int; var x, y, seed, dx, dy, phase, spin, rate, radius, glow: Double; var k: Int }
    private struct Seam { var x, y, at, strength: Double; var k: Int }

    private static let letters = Array("VANTA01MNKXVWZ#48%@$&{}[]/:+=*<>")
    private static var glyphs: [Int: UIImage] = [:]
    private let noiseMap = (0..<16384).map { _ in Double.random(in: 0..<1) }
    private let old: UIImage
    private var pitch = 2.65
    private var cols = 0
    private var rows = 0
    private var born: [Double] = []
    private var back: [Double] = []
    private var dust: [Dust] = []
    private var seams: [Seam] = []

    init(frame: CGRect, old: UIImage, panels: [CGRect]) {
        self.old = old
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        build(panels)
    }

    required init?(coder: NSCoder) { nil }

    private func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    private func smooth(_ x: Double) -> Double {
        let v = clamp(x)
        return v * v * (3 - 2 * v)
    }

    private func noise(_ x: Double, _ y: Double) -> Double {
        let fx = floor(x), fy = floor(y)
        let u = smooth(x - fx), v = smooth(y - fy)
        let ix = Int(fx), iy = Int(fy)
        func at(_ a: Int, _ b: Int) -> Double { noiseMap[(a & 127) + ((b & 127) << 7)] }
        let top = (1 - u) * at(ix, iy) + u * at(ix + 1, iy)
        let low = (1 - u) * at(ix, iy + 1) + u * at(ix + 1, iy + 1)
        return top * (1 - v) + low * v
    }

    private func cell(_ x: Double, _ y: Double) -> Int {
        let c = min(cols - 1, max(0, Int(floor(x / pitch))))
        let r = min(rows - 1, max(0, Int(floor(y / pitch))))
        return c + cols * r
    }

    private func build(_ panels: [CGRect]) {
        let w = Double(bounds.width), h = Double(bounds.height)
        pitch = max(2.65, (w * h / 100000).squareRoot())
        cols = Int(ceil(w / pitch))
        rows = Int(ceil(h / pitch))
        let count = cols * rows
        var cost = [Double](repeating: 0, count: count)
        born = [Double](repeating: 4000, count: count)
        for i in 0..<count {
            let x = Double(i % cols) * pitch, y = Double(i / cols) * pitch
            let swell = noise(x / 65, y / 63)
            let dimple = noise(x / 21 + swell * 2, y / 21 + swell * 2)
            cost[i] = pitch * (1.14 + 2.24 * dimple + 1.76 * swell)
        }
        let stride = w <= 540 ? 3 : 2
        for i in 0..<count where (i % cols) % stride == 0 && (i / cols) % stride == 0 {
            let x = Double(i % cols) * pitch, y = Double(i / cols) * pitch
            let p = noise(Double(i % cols) * 0.076, Double(i / cols) * 0.091)
            let q = noise(Double(i % cols) * 0.33, Double(i / cols) * 0.31)
            let seed = Double.random(in: 0..<1)
            let bend = noise(x / 172 + 5, y / 126 + 9), fold = noise(x / 81 - 12, y / 110 + 4)
            let u = x / 108 + 1.58 * (fold - 0.5), v = y / 104 + 1.42 * (bend - 0.5)
            let lump = noise(u + 10, v - 17), pore = noise(u * 1.95 + 4, v * 1.82)
            dust.append(Dust(i: i, x: x, y: y, seed: seed, dx: (p - 0.5) * 71, dy: (q - 0.5) * 65,
                             phase: lump * 8.1 + fold * 2.3, spin: (bend - 0.5) * 6.7 + pore * 3.6,
                             rate: 1.2 + 1.7 * fold, radius: 1.3 + 3.8 * pore, glow: 0.54 + 0.54 * bend,
                             k: Int(seed * Double(Self.letters.count))))
        }

        func launch(_ x: Double, _ y: Double, _ at: Double) {
            if x < 0 || x >= w || y < 0 || y >= h { return }
            let i = cell(x, y)
            born[i] = min(born[i], at)
        }
        func front(_ path: [(Double, Double)], _ at: Double, _ span: Double) {
            for j in 1..<path.count {
                let a = path[j - 1], b = path[j]
                let n = Int(ceil(hypot(b.0 - a.0, b.1 - a.1) / 4))
                for k in 0..<n {
                    let u = Double(k) / Double(n)
                    let f = (Double(j - 1) + u) / Double(path.count - 1)
                    launch(a.0 + (b.0 - a.0) * u, a.1 + (b.1 - a.1) * u, at + span * f)
                }
            }
        }

        var contacts: [(x: Double, y: Double, sx: Double, sy: Double, width: Double)] = []
        for r in panels {
            let width = Double(r.width)
            let indent = min(width * 0.19, 84)
            contacts.append((Double(r.minX) + indent, Double(r.maxY) - 1, 1, -1, width))
            if width > 160 { contacts.append((Double(r.maxX) - indent, Double(r.minY) + 1, -1, 1, width)) }
            if r.height > 200 { contacts.append((Double(r.minX) + 1, Double(r.minY + r.height * 0.47), 1, -1, width)) }
        }
        if contacts.isEmpty { contacts.append((w / 2, h * 0.52, 1, -1, w * 0.78)) }
        let ox = w * 0.46, oy = h * 0.5
        for a in contacts {
            let lag = 85 + hypot((a.x - ox) * 0.64, a.y - oy) / hypot(w * 0.56, h) * 785
            let bend = (noise(a.x / 67, a.y / 95) - 0.5) * min(w * 0.2, 194)
            let dx = a.x - ox, dy = a.y - oy
            front([(ox, oy), (ox + dx * 0.38, oy + dy * 0.15), (ox + dx * 0.65 + bend, oy + dy * 0.51),
                   (a.x - bend * 0.48, oy + dy * 0.81), (a.x, a.y)], 0, lag)
            let span = min(a.width * 0.39, 215)
            front([(a.x, a.y), (a.x + a.sx * span * 0.36, a.y + a.sy * 23),
                   (a.x + a.sx * span * 0.59, a.y + a.sy * (42 + bend * 0.27)),
                   (a.x + a.sx * span, a.y + a.sy * 71)], lag, 375)
        }
        launch(ox, oy, 0)

        for _ in 0..<2 {
            for i in (cols + 1)..<max(cols + 1, count) {
                let q = cost[i], side = i % cols != 0
                born[i] = min(born[i], born[i - cols] + q, side ? born[i - 1] + q : 4000,
                              side ? born[i - cols - 1] + q * 1.38 : 4000)
            }
            for i in Swift.stride(from: count - cols - 2, through: 0, by: -1) {
                let q = cost[i], side = (i + 1) % cols != 0
                born[i] = min(born[i], born[i + cols] + q, side ? born[i + 1] + q : 4000,
                              side ? born[i + cols + 1] + q * 1.38 : 4000)
            }
        }
        back = born
        for i in 0..<count {
            let x = Double(i % cols), y = Double(i / cols)
            let p = noise(x * 0.076, y * 0.091), q = noise(x * 0.33, y * 0.31)
            born[i] = min(1490 + 110 * p, born[i] + (p - 0.5) * 166 + (q - 0.5) * 95)
            back[i] = born[i] + 161 + 57 * q
        }
    }

    // 新页气泡排版后再生成接缝。
    private func seed(_ panels: [CGRect]) {
        let w = Double(bounds.width), h = Double(bounds.height)
        for b in panels.prefix(10) {
            let bw = Double(b.width), bh = Double(b.height)
            let r = max(1, min(18, bw / 3, bh / 3))
            let a = bw - 2 * r, d = bh - 2 * r, z = Double.pi * r / 2
            let half = a + d + 2 * z
            func point(_ raw: Double, _ offset: Double) -> (Double, Double) {
                var s = (raw + 4 * half).truncatingRemainder(dividingBy: 2 * half)
                let flip = s >= half
                if flip { s -= half }
                var x = 0.0, y = 0.0
                if s < a {
                    x = r + s
                    y = -offset
                } else if s < a + z {
                    let u = (s - a) / r
                    x = bw - r + sin(u) * (r + offset)
                    y = r - cos(u) * (r + offset)
                } else if s < a + z + d {
                    x = bw + offset
                    y = r + s - a - z
                } else {
                    let u = (s - a - z - d) / r
                    x = bw - r + cos(u) * (r + offset)
                    y = bh - r + sin(u) * (r + offset)
                }
                return flip ? (Double(b.maxX) - x, Double(b.maxY) - y) : (Double(b.minX) + x, Double(b.minY) + y)
            }
            for i in 0..<2 {
                for j in Swift.stride(from: 0.0, to: half, by: 4.15) {
                    let s = half + a + z / 2 - half * Double(i) + j
                    let (x, y) = point(s, 0)
                    if x < 1 || x > w - 1 || y < 0 || y > h - 38 { continue }
                    let f = noise(x / 47, y / 62)
                    let (xx, yy) = point(s, 2.65 * sin(s * 0.064 + f * 3.1) + (f - 0.5) * 5.5)
                    seams.append(Seam(x: xx, y: yy, at: back[cell(x, y)] - 52, strength: 0.44 + 0.54 * f,
                                      k: Int(noise(xx * 0.32, yy * 0.47) * Double(Self.letters.count))))
                }
            }
        }
    }

    private func maskImage(_ alpha: (Int) -> Double, _ r: Double, _ g: Double, _ b: Double) -> UIImage? {
        var bytes = [UInt8](repeating: 0, count: cols * rows * 4)
        for i in 0..<(cols * rows) {
            let a = min(255, max(0, alpha(i)))
            bytes[i * 4] = UInt8(r * a / 255)
            bytes[i * 4 + 1] = UInt8(g * a / 255)
            bytes[i * 4 + 2] = UInt8(b * a / 255)
            bytes[i * 4 + 3] = UInt8(a)
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(width: cols, height: rows, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: cols * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true,
                                  intent: .defaultIntent) else { return nil }
        return UIImage(cgImage: image)
    }

    private func glyph(_ k: Int, _ x: Double, _ y: Double, _ size: Double, _ alpha: Double) {
        let s = max(4, Int(size.rounded()))
        let key = s * 100 + k
        let image: UIImage
        if let cached = Self.glyphs[key] {
            image = cached
        } else {
            let box = CGSize(width: s, height: s * 3 / 2)
            image = UIGraphicsImageRenderer(size: box).image { _ in
                let text = NSAttributedString(string: String(Self.letters[k]), attributes: [
                    .font: UIFont.monospacedSystemFont(ofSize: CGFloat(s) * 1.25, weight: .bold),
                    .foregroundColor: UIColor(red: 242 / 255, green: 244 / 255, blue: 246 / 255, alpha: 1)
                ])
                let t = text.size()
                text.draw(at: CGPoint(x: (box.width - t.width) / 2, y: (box.height - t.height) / 2))
            }
            Self.glyphs[key] = image
        }
        image.draw(at: CGPoint(x: x - Double(s) / 2, y: y - Double(s) * 0.75),
                   blendMode: .normal, alpha: CGFloat(clamp(alpha) * 0.88))
    }

    override func draw(_ rect: CGRect) {
        if ms <= 0 {
            old.draw(in: bounds)
            return
        }
        if seams.isEmpty, let panels = newPanels?(), !panels.isEmpty { seed(panels) }
        let area = CGRect(x: 0, y: 0, width: Double(cols) * pitch, height: Double(rows) * pitch)
        if ms < 1720 {
            old.draw(in: bounds)
            maskImage({ i in
                let age = ms - born[i]
                return age <= 51 ? 255 : 5 * (102 - age)
            }, 255, 255, 255)?.draw(in: area, blendMode: .destinationIn, alpha: 1)
        }
        maskImage({ i in 5 * min(ms - born[i], back[i] - ms) }, 2, 4, 6)?.draw(in: area)

        let count = Self.letters.count
        let step = Int(ms / 92)
        for p in dust {
            let age = ms - born[p.i], left = back[p.i] - ms
            if age >= 135 && left >= 115 && p.seed >= 0.53 {
                let a = smooth((age - 135) / 190) * smooth((left - 115) / 200)
                let sec = ms * 0.001, swirl = p.phase + sec * p.rate
                let curl = p.spin - sec * (1.94 + 0.61 * p.glow) + 0.76 * sin(swirl)
                let heat = 0.52 + 0.29 * cos(swirl) + 0.19 * sin(curl * 1.24 + p.phase)
                let dx = p.radius * (cos(curl) * 0.73 + 0.45 * sin(swirl * 1.31)) + Double(p.k % 5 - 2) * 0.65
                let dy = p.radius * (sin(curl) * 0.81 + 0.38 * cos(swirl + 0.8))
                glyph(p.k, p.x + dx, p.y + dy, 7.8, a * (0.026 + 0.21 * heat * heat * p.glow) * p.seed)
            }
            let near = age - 56
            if near < -49 || near > 293 { continue }
            let lift = clamp(near / 280), edge = 1 - clamp(abs(near - 22) / 100)
            let fade = smooth((near + 49) / 80) * (1 - lift)
            if fade < 0.02 || p.seed < 0.26 + 0.27 * lift { continue }
            let sign: Double = left < age ? -1 : 1
            glyph((p.k + step) % count, p.x + lift * p.dx, p.y + lift * p.dy + sign * lift * 24,
                  5 + 3 * p.seed + 2 * edge, fade * (0.24 + 0.37 * edge + 0.31 * p.seed))
        }
        for s in seams {
            let age = ms - s.at
            if age < 0 || age > 685 { continue }
            let head = 1 - smooth(age / 168)
            glyph((s.k + Int(head * 6)) % count, s.x, s.y, 6.8 + head * 4,
                  s.strength * (0.21 + 0.42 * head) * (1 - smooth((age - 215) / 470)))
        }
    }
}
