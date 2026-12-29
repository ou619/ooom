import SwiftUI

extension View {
    /// Report only the first and last content rows. The strips are drawn once,
    /// above the whole list, by `vantaPanelOverlay()`, so cells can't clip them.
    func vantaPanelEnds(_ edges: Edge.Set, seed: Int, group: String? = nil) -> some View {
        modifier(VantaPanelEndsReport(edges: edges, seed: seed, group: group))
            .listRowBackground(VantaSettingsRowSurface(edges: edges))
    }

    /// 框外的 header / footer 文字上报给分组层避让；空 edges 表示只是文字。
    func vantaPanelInk() -> some View {
        anchorPreference(key: VantaPanelEndsKey.self, value: .bounds) { anchor in
            [VantaPanelEnd(edges: [], seed: 0, key: "", bounds: anchor, gap: VantaCellGap())]
        }
    }

    /// Apply once on each List or Form that uses `vantaPanelEnds`.
    @ViewBuilder func vantaPanelOverlay() -> some View {
        #if DEBUG
        // A/B switch for the frame-rate comparison in UI tests.
        if ProcessInfo.processInfo.arguments.contains("--vanta-no-panel-layer") {
            overlay(alignment: .bottomLeading) { VantaFPSProbe() }
        } else {
            vantaPanelLayer().overlay(alignment: .bottomLeading) { VantaFPSProbe() }
        }
        #else
        vantaPanelLayer()
        #endif
    }

    private func vantaPanelLayer() -> some View {
        overlayPreferenceValue(VantaPanelEndsKey.self) { ends in
            VantaPanelRecall { memory in
            GeometryReader { proxy in
                let reported = ends.map {
                    VantaPanelRow(edges: $0.edges, seed: $0.seed, key: $0.key, rect: proxy[$0.bounds], gap: $0.gap)
                }
                // 空 edges 是框外文字，不参与画边和分组。
                let rows = reported.filter { !$0.edges.isEmpty }
                let marks = reported.filter { $0.edges.isEmpty }.map { $0.rect }
                let groups = vantaPanelGroups(rows, width: proxy.size.width, memory: memory)
                ZStack(alignment: .topLeading) {
                    ForEach(rows, id: \.stableID) { row in
                        if row.edges.contains(.top) {
                            VantaPanelStrip(top: true, seed: row.seed, width: proxy.size.width)
                                .equatable()
                                .offset(y: row.topEdge - 20)
                        }
                        if row.edges.contains(.bottom) {
                            VantaPanelStrip(top: false, seed: row.seed, width: proxy.size.width)
                                .equatable()
                                .offset(y: row.bottomEdge - 20)
                        }
                    }
                    ForEach(groups.indices, id: \.self) { i in
                        VantaPanelSkin(seed: groups[i].seed,
                                       size: CGSize(width: groups[i].rect.width.rounded(),
                                                    height: groups[i].rect.height.rounded()),
                                       ink: memory.ink(for: groups[i].key, box: groups[i].rect, marks: marks))
                            .equatable()
                            .offset(x: groups[i].rect.minX, y: groups[i].rect.minY)
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// Drawn once per width and seed; scrolling only moves it.
private struct VantaPanelStrip: View, Equatable {
    let top: Bool
    let seed: Int
    let width: CGFloat

    var body: some View {
        VantaStill(key: "strip-\(top)-\(seed)-\(width)", pad: 0, content:
            VantaPanelEnds(rows: [VantaPanelRow(edges: top ? .top : .bottom, seed: seed, key: "",
                                                rect: CGRect(x: 0, y: top ? 26.5 : 13.5, width: 0, height: 0))])
                .frame(width: width, height: 40))
    }
}

/// Arms and corners of one box, redrawn only when its size or seed changes.
private struct VantaPanelSkin: View, Equatable {
    let seed: Int
    let size: CGSize
    /// 框外文字矩形，框局部坐标。
    var ink: [CGRect] = []

    var body: some View {
        let hole = CGRect(origin: .zero, size: size).insetBy(dx: min(14, size.width * 0.1), dy: 9)
        let inkKey = ink.map { "\($0.minX),\($0.minY),\($0.width),\($0.height)" }.joined(separator: ";")
        // The 24pt pad keeps the outer strands inside the bitmap.
        VantaStill(key: "skin-\(seed)-\(size.width)x\(size.height)-\(inkKey)", pad: 24, content:
            Color.clear
                .frame(width: size.width, height: size.height)
                .overlay(alignment: .topLeading) {
                    VantaGroupArms(groups: [VantaPanelGroup(seed: seed, rect: CGRect(origin: CGPoint(x: 24, y: 24), size: size))],
                                   holes: [hole.offsetBy(dx: 24, dy: 24)],
                                   ink: ink.map { $0.offsetBy(dx: 24, dy: 24) })
                        .frame(width: size.width + 48, height: size.height + 48)
                        .offset(x: -24, y: -24)
                }
                .overlay { VantaEmbrace(seed: seed, small: size.height < 64, holes: [hole], ink: ink, margin: 20, marginY: 200) })
    }
}

/// Shows the live drawing once, then a cached bitmap at screen scale.
private struct VantaStill<Content: View>: View {
    let key: String
    let pad: CGFloat
    let content: Content
    @Environment(\.displayScale) private var scale
    @State private var shot: (key: String, image: UIImage)?

    // Private state would otherwise make the memberwise init private.
    init(key: String, pad: CGFloat, content: Content) {
        self.key = key
        self.pad = pad
        self.content = content
    }

    var body: some View {
        let full = "\(key)@\(scale)"
        Group {
            // A cache hit shows the bitmap at once, even if this view was re-identified.
            if let image = VantaStillCache.store.object(forKey: full as NSString)
                ?? (shot?.key == full ? shot?.image : nil) {
                Image(uiImage: image).padding(-pad)
            } else {
                content
            }
        }
        .task(id: full) {
            if let image = VantaStillCache.image(full, scale: scale,
                                                 content: content.padding(pad).environment(\.colorScheme, .dark)) {
                shot = (full, image)
            }
        }
    }
}

@MainActor private enum VantaStillCache {
    static let store: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 96 << 20
        return cache
    }()

    static func image<V: View>(_ key: String, scale: CGFloat, content: V) -> UIImage? {
        if let hit = store.object(forKey: key as NSString) { return hit }
        let renderer = ImageRenderer(content: content)
        renderer.scale = scale
        guard let image = renderer.uiImage else { return nil }
        let cost = Int(image.size.width * image.size.height * scale * scale) * 4
        store.setObject(image, forKey: key as NSString, cost: cost)
        return image
    }
}

private extension VantaPanelRow {
    var stableID: String { "\(key)-\(edges.rawValue)" }
}

#if DEBUG
/// Frame counter the UI test reads; shown only with the fixture argument.
struct VantaFPSProbe: View {
    @StateObject private var monitor = FPSMonitor()

    var body: some View {
        if ProcessInfo.processInfo.arguments.contains("--vanta-ui-fixture") {
            Text(verbatim: "FPS:\(monitor.avgFPS)/\(monitor.minFPS)/\(monitor.maxFPS)/\(monitor.dropCount)")
                .font(.system(size: 1))
                .foregroundColor(.clear)
                .accessibilityIdentifier("fpsData")
                .allowsHitTesting(false)
                .onAppear { monitor.start() }
                .onDisappear { monitor.stop() }
        }
    }
}
#endif

/// Remembers each box height, so a box with one end off screen can still be drawn.
final class VantaPanelMemory {
    var heights: [String: CGFloat] = [:]
    private var seen: [String: [CGRect]] = [:]

    /// 框外文字换成框局部坐标并取整；滚出屏幕不再上报的沿用上次位置。
    func ink(for key: String, box: CGRect, marks: [CGRect]) -> [CGRect] {
        // 24pt 出血加 15pt 避让半径之外的文字碰不到这个框的丝。
        let reach = CGRect(origin: .zero, size: box.size).insetBy(dx: -39, dy: -39)
        // A new box height moves the footer, so start over.
        let slot = "\(key)|\(Int(box.height.rounded()))"
        var kept = seen[slot] ?? []
        for mark in marks {
            let local = mark.offsetBy(dx: -box.minX, dy: -box.minY).integral
            guard local.intersects(reach) else { continue }
            let same = kept.contains {
                abs($0.minX - local.minX) <= 2 && abs($0.minY - local.minY) <= 2
                    && abs($0.width - local.width) <= 2 && abs($0.height - local.height) <= 2
            }
            if same { continue }
            kept.removeAll { $0.intersects(local) }
            kept.append(local)
        }
        kept.sort { ($0.minY, $0.minX) < ($1.minY, $1.minX) }
        seen[slot] = kept
        return kept
    }
}

// `memory` is not private, or the memberwise init would be hidden.
struct VantaPanelRecall<Content: View>: View {
    @State var memory = VantaPanelMemory()
    @ViewBuilder let content: (VantaPanelMemory) -> Content

    var body: some View { content(memory) }
}

private func vantaPanelGroups(_ rows: [VantaPanelRow], width: CGFloat, memory: VantaPanelMemory) -> [VantaPanelGroup] {
    var tops: [String: VantaPanelRow] = [:]
    var out: [VantaPanelGroup] = []
    func add(_ row: VantaPanelRow, _ y: CGFloat, _ h: CGFloat) {
        out.append(VantaPanelGroup(seed: row.seed, rect: CGRect(x: 20, y: y, width: width - 40, height: h),
                                   key: row.key))
    }
    for row in rows.sorted(by: { $0.rect.minY < $1.rect.minY }) {
        if row.edges.contains(.top) { tops[row.key] = row }
        if row.edges.contains(.bottom) {
            let end = row.bottomEdge
            if let top = tops.removeValue(forKey: row.key) {
                let y = top.topEdge
                memory.heights[row.key] = end - y
                add(row, y, end - y)
            } else if let h = memory.heights[row.key] {
                add(row, end - h, h)
            }
        }
    }
    for (key, top) in tops.sorted(by: { $0.key < $1.key }) {
        if let h = memory.heights[key] { add(top, top.topEdge, h) }
    }
    return out
}

private struct VantaPanelEnd {
    let edges: Edge.Set
    let seed: Int
    let key: String
    let bounds: Anchor<CGRect>
    let gap: VantaCellGap
}

/// 行内容到格子上下真实边的距离；量到之前沿用原来的 6.5。
private struct VantaCellGap: Equatable {
    var top: CGFloat = 6.5
    var bottom: CGFloat = 6.5
}

/// 只在排版时量一次边距，滚动不改变它。
private struct VantaPanelEndsReport: ViewModifier {
    let edges: Edge.Set
    let seed: Int
    let group: String?
    // 不能标 private，否则成员初始化器在结构体外不可用。
    @State var gap = VantaCellGap()

    func body(content: Content) -> some View {
        content
            .background(VantaCellProbe { if $0 != gap { gap = $0 } })
            .anchorPreference(key: VantaPanelEndsKey.self, value: .bounds) { anchor in
                edges.isEmpty ? [] : [VantaPanelEnd(edges: edges, seed: seed, key: group ?? "\(seed)",
                                                    bounds: anchor, gap: gap)]
            }
    }
}

private struct VantaCellProbe: UIViewRepresentable {
    let report: (VantaCellGap) -> Void

    func makeUIView(context: Context) -> VantaCellProbeView {
        let view = VantaCellProbeView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: VantaCellProbeView, context: Context) {
        view.report = report
        view.setNeedsLayout()
    }
}

private final class VantaCellProbeView: UIView {
    var report: ((VantaCellGap) -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        DispatchQueue.main.async { [weak self] in self?.measure() }
    }

    private func measure() {
        guard window != nil else { return }
        var next = superview
        while let view = next, !(view is UICollectionViewCell || view is UITableViewCell) {
            next = view.superview
        }
        guard let cell = next else { return }
        let frame = convert(bounds, to: cell)
        let top = (frame.minY * 2).rounded() / 2
        let bottom = ((cell.bounds.height - frame.maxY) * 2).rounded() / 2
        guard top >= 0, bottom >= 0 else { return }
        report?(VantaCellGap(top: top, bottom: bottom))
    }
}

private struct VantaPanelEndsKey: PreferenceKey {
    static var defaultValue: [VantaPanelEnd] { [] }

    static func reduce(value: inout [VantaPanelEnd], nextValue: () -> [VantaPanelEnd]) {
        value.append(contentsOf: nextValue())
    }
}

private struct VantaPanelRow {
    let edges: Edge.Set
    let seed: Int
    let key: String
    let rect: CGRect
    var gap = VantaCellGap()

    var topEdge: CGFloat { rect.minY - gap.top }
    var bottomEdge: CGFloat { rect.maxY + gap.bottom }
}

private struct VantaPanelEnds: View {
    let rows: [VantaPanelRow]

    var body: some View {
        Canvas { context, size in
            let inset: CGFloat = 20
            let width = Double(size.width - inset * 2)
            guard width > 40, size.height > 0 else { return }
            let marks = VantaSilkLattice.alphabet
            let font = Font.system(size: 7.9, weight: .semibold, design: .monospaced)
            let ink = VantaPalette.rgb(242, 244, 246)
            func horizontal(_ y: CGFloat, _ sign: CGFloat, _ key: Int) {
                guard y > -12, y < size.height + 12 else { return }
                var line = Path()
                line.move(to: CGPoint(x: inset + 20, y: y))
                line.addLine(to: CGPoint(x: size.width - inset - 20, y: y))
                var strip = context
                strip.stroke(line, with: .color(.white.opacity(18.0 / 255)), lineWidth: 1)
                let dx = VantaSilkLattice.dx
                for i in 0..<Int(width / dx) {
                    let x = (Double(i) + 0.5) * dx
                    guard x > 14, x < width - 14 else { continue }
                    let phase = x * 0.043 + Double(key)
                    let braid = 0.5 + 0.5 * cos(phase + 0.81 * sin(0.092 * x + Double(key)))
                    let knot = braid * braid
                    guard knot >= 0.23 else { continue }
                    for row in 0...1 {
                        let index = key * 873 + i * 317 + row * 67
                        let grain = VantaSilkLattice.noise(index)
                        guard grain < 0.6, row == 0 || knot > 0.61 else { continue }
                        let pick = Int(VantaSilkLattice.noise(index + 93618) * Double(marks.count))
                        let offset = CGFloat(Double(row) * VantaSilkLattice.dy + 1.65 * sin(phase))
                        strip.opacity = (0.16 + 0.24 * knot) * (1 - grain) * (row == 0 ? 1 : 0.52)
                        strip.draw(Text(verbatim: String(marks[pick])).font(font).foregroundColor(ink),
                                   at: CGPoint(x: inset + CGFloat(x), y: y + sign * offset))
                    }
                }
            }
            for row in rows {
                if row.edges.contains(.top) { horizontal(row.rect.minY - 6.5, 1, row.seed) }
                if row.edges.contains(.bottom) { horizontal(row.rect.maxY + 6.5, -1, row.seed + 977) }
            }
        }
    }
}

/// V6 panel rim dust on the two sides of a grouped row, drawn still.
struct VantaGroupDust: View {
    @State private var seed = Int.random(in: 0..<100_000)

    var body: some View {
        Canvas { context, size in
            let ink = VantaPalette.rgb(242, 244, 246)
            // Resolve each glyph once per canvas, then reuse it.
            let glyphs = VantaSilkLattice.alphabet.map {
                context.resolve(Text(verbatim: String($0))
                    .font(.system(size: 7.9, weight: .semibold, design: .monospaced))
                    .foregroundColor(ink))
            }
            for side in 0..<2 {
                var i = seed + side * 977
                var y = 3.5
                let x: Double = side == 0 ? 2.4 : Double(size.width) - 2.4
                while y < Double(size.height) {
                    let tide: Double = sin(Double(i) * 0.9) + cos(Double(i) * 1.7)
                    if tide >= 0.06 && VantaSilkLattice.noise(i * 31 + 9) >= 0.29 {
                        let light: Double = (0.31 + 0.1 * tide) * (0.28 + VantaSilkLattice.noise(i * 29 + 43))
                        let grain: Double = 0.34 + 0.74 * VantaSilkLattice.noise(i + 175)
                        let pick = Int(VantaSilkLattice.noise(i + 93618) * Double(glyphs.count))
                        var g = context
                        g.opacity = min(0.94, light * grain * 0.9)
                        g.draw(glyphs[pick], at: CGPoint(x: x, y: y))
                    }
                    i += 1
                    y += 6.3
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
