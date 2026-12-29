import SwiftUI

struct VantaDiscCut: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: rect.origin)
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.78))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.78, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

struct VantaSettingsGlyph: View {
    let symbol: String
    var body: some View {
        Image(systemName: symbol)
            .resizable()
            .scaledToFit()
            .frame(width: 16, height: 16)
            .foregroundStyle(VantaPalette.rgb(233, 234, 236))
            .frame(width: 26, height: 26)
            .background(VantaSettingsIconSurface())
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            .accessibilityHidden(true)
    }
}

/// Apply on each section, never on List itself. Horizontal shading joins across rows.
struct VantaSettingsRowSurface: View {
    var edges: Edge.Set = []

    var body: some View {
        let top: CGFloat = edges.contains(.top) ? 22 : 0
        let bottom: CGFloat = edges.contains(.bottom) ? 22 : 0
        VantaPalette.rgb(20, 21, 22)
            .overlay { VantaGroupSheen() }
            .overlay(alignment: .leading) { Color.white.opacity(0.07).frame(width: 1) }
            .overlay(alignment: .trailing) { Color.white.opacity(0.07).frame(width: 1) }
            .overlay(alignment: .top) {
                // 样板 1040 行：inset 0 1px 0 #ffffff0a，只在整组框首行。
                if top > 0 { Color.white.opacity(10.0 / 255).frame(height: 1) }
            }
            .overlay { VantaGroupDust() }
            .clipShape(UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(
                topLeading: top, bottomLeading: bottom, bottomTrailing: bottom, topTrailing: top)))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 样板 1040 行的 125 度淡渐变。按整组框铺，各行只画落在自己身上的那一段。
private struct VantaGroupSheen: View {
    /// 整组框，本行局部坐标。
    @State private var group: CGRect?

    var body: some View {
        GeometryReader { proxy in
            if let box = group, proxy.size.width > 0, proxy.size.height > 0 {
                // CSS 125deg：方向 (0.8192, 0.5736)。
                let x: CGFloat = 0.8192
                let y: CGFloat = 0.5736
                let half = (box.width * x + box.height * y) / 2
                LinearGradient(
                    stops: [.init(color: .white.opacity(7.0 / 255), location: 0),
                            .init(color: .white.opacity(0), location: 0.54)],
                    startPoint: UnitPoint(x: (box.midX - x * half) / proxy.size.width,
                                          y: (box.midY - y * half) / proxy.size.height),
                    endPoint: UnitPoint(x: (box.midX + x * half) / proxy.size.width,
                                        y: (box.midY + y * half) / proxy.size.height))
            }
        }
        .background(VantaSectionProbe { if $0 != group { group = $0 } })
    }
}

private struct VantaSectionProbe: UIViewRepresentable {
    let report: (CGRect) -> Void

    func makeUIView(context: Context) -> VantaSectionProbeView {
        let view = VantaSectionProbeView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: VantaSectionProbeView, context: Context) {
        view.report = report
        view.setNeedsLayout()
    }
}

private final class VantaSectionProbeView: UIView {
    var report: ((CGRect) -> Void)?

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
        var cell: UICollectionViewCell?
        var next = superview
        while let view = next, !(view is UICollectionView) {
            if let found = view as? UICollectionViewCell { cell = found }
            next = view.superview
        }
        guard let list = next as? UICollectionView, let cell,
              let path = list.indexPath(for: cell) else { return }
        let count = list.numberOfItems(inSection: path.section)
        guard count > 0,
              let first = list.layoutAttributesForItem(at: IndexPath(item: 0, section: path.section)),
              let last = list.layoutAttributesForItem(at: IndexPath(item: count - 1, section: path.section))
        else { return }
        report?(convert(first.frame.union(last.frame), from: list))
    }
}

/// Shared V6 contour for the composer and its inner usage glow.
struct VantaComposerOutline: Shape {
    static let largeRadius: CGFloat = 28
    static let smallRadius: CGFloat = 17

    func path(in rect: CGRect) -> Path {
        let large = min(Self.largeRadius, min(rect.width, rect.height) / 2)
        let small = min(Self.smallRadius, large)
        let radii = RectangleCornerRadii(topLeading: large, bottomLeading: small,
                                         bottomTrailing: large, topTrailing: small)
        return UnevenRoundedRectangle(cornerRadii: radii, style: .continuous).path(in: rect)
    }
}

/// One finite side highlight. Doesn't move the form, own a gesture, or delay navigation.
struct VantaPageReveal: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var entered = false
    var body: some View {
        GeometryReader { proxy in
            if !reduceMotion {
                LinearGradient(colors: [.clear, VantaPalette.gray(238), .clear],
                               startPoint: .top, endPoint: .bottom)
                    .frame(width: 3, height: 48)
                    .shadow(color: .white.opacity(0.34), radius: 6)
                    .position(x: 4, y: proxy.size.height * (entered ? 0.82 : 0.12))
                    .opacity(entered ? 0 : 0.95)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.56)) { entered = true }
        }
        .onDisappear { entered = false }
    }
}
