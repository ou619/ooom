import SwiftUI

struct OpenUIContentView<Markdown: View>: View {
    private let text: String
    private let isStreaming: Bool
    private let onFollowUp: (String) -> Void
    private let markdown: (String) -> Markdown

    init(text: String, isStreaming: Bool,
         onFollowUp: @escaping (String) -> Void,
         @ViewBuilder markdown: @escaping (String) -> Markdown) {
        self.text = text
        self.isStreaming = isStreaming
        self.onFollowUp = onFollowUp
        self.markdown = markdown
    }

    var body: some View {
        let parts = OpenUIDocument.segments(text)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(parts.indices, id: \.self) { i in part(parts[i]) }
        }
    }

    @ViewBuilder
    private func part(_ s: OpenUISegment) -> some View {
        if let program = s.program,
           let nodes = OpenUIDocument.parse(program, strict: s.closed || !isStreaming) {
            OpenUISiblings(nodes: nodes, seed: 0, spacing: 0, onFollowUp: onFollowUp)
        } else {
            markdown(s.raw)
        }
    }
}

// V6's adjacent block margins collapse. Keep both outside margins, and
// leave other node pairs (including the follow-up controls) unchanged.
private struct OpenUISiblings: View {
    let nodes: [OpenUINode]
    let seed: Int
    let spacing: CGFloat
    let onFollowUp: (String) -> Void
    private let margin: CGFloat = 17

    private func isCard(_ index: Int) -> Bool {
        guard nodes.indices.contains(index), case .card = nodes[index] else { return false }
        return true
    }

    private func top(_ index: Int) -> CGFloat {
        let gap = index == 0 ? 0 : spacing
        guard isCard(index) else { return gap }
        if index == 0 { return margin }
        return isCard(index - 1) ? 0 : gap + margin
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(nodes.indices, id: \.self) { i in
                OpenUINodeView(node: nodes[i], seed: seed + i, onFollowUp: onFollowUp)
                    .padding(.top, top(i))
                    .padding(.bottom, isCard(i) ? margin : 0)
            }
        }
    }
}

struct OpenUINodeView: View {
    let node: OpenUINode
    let seed: Int
    let onFollowUp: (String) -> Void

    var body: some View {
        switch node {
        case .summary(let s):
            Text(verbatim: s)
                .font(.system(size: 14))
                .lineSpacing(5)
                .foregroundColor(VantaPalette.gray(236))
                .fixedSize(horizontal: false, vertical: true)
        case .table(let head, let rows):
            OpenUICompareTable(head: head, rows: rows)
        case .bars(let labels, let values, let texts):
            OpenUIBars(labels: labels, values: values, texts: texts)
        case .followUps(let items):
            OpenUIFollowUps(items: items, onFollowUp: onFollowUp)
        case .card(let title, let children):
            OpenUICard(title: title, children: children, seed: seed, onFollowUp: onFollowUp)
        }
    }
}

struct OpenUICard: View {
    let title: String
    let children: [OpenUINode]
    let seed: Int
    let onFollowUp: (String) -> Void

    private var form: OpenUIStrands.Form? {
        switch children.first {
        case .summary?: return .summary
        case .table?: return .table
        case .bars?: return .bars
        default: return nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !title.isEmpty {
                Text(verbatim: title)
                    .font(.system(size: 15, weight: .semibold))
                    .kerning(0.15)
                    .foregroundColor(VantaPalette.gray(236))
            }
            OpenUISiblings(nodes: children, seed: seed, spacing: 6, onFollowUp: onFollowUp)
        }
        .vantaInk()
        .padding(.horizontal, 15)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OpenUICardSurface())
        .background {
            if let form { OpenUIStrands(form: form, seed: seed) }
        }
        .overlayPreferenceValue(VantaInkKey.self) { marks in
            GeometryReader { proxy in
                if form == nil { VantaEmbrace(seed: seed, holes: marks.map { proxy[$0] }, margin: 16) }
            }
        }
    }
}

private struct OpenUICardSurface: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var swept = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .circular)
        ZStack(alignment: .top) {
            VantaPalette.gray(9)
            EllipticalGradient(stops: [
                .init(color: VantaPalette.gray(23), location: 0),
                .init(color: VantaPalette.gray(9), location: 0.82)
            ], center: .topLeading, startRadiusFraction: 0, endRadiusFraction: 1)
                .scaleEffect(x: 1, y: 1.45, anchor: .top)
            Color.white.opacity(0.035).frame(height: 1).padding(.top, 1)
            GeometryReader { geo in
                LinearGradient(colors: [.clear, .white, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(height: 1)
                    .opacity(0.55)
                    .offset(x: swept || reduceMotion ? 0 : -geo.size.width)
            }
        }
        .overlay(alignment: .bottom) { Color.black.frame(height: 2) }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.125), lineWidth: 1))
        .onAppear {
            withAnimation(.easeOut(duration: 1.2)) { swept = true }
        }
    }
}

struct OpenUICompareTable: View {
    let head: [String]
    let rows: [[String]]

    var body: some View {
        OpenUITableLayout(columns: head.count,
                          minimums: OpenUITableLayout.longestWords(head: head, rows: rows)) {
            ForEach(head.indices, id: \.self) { i in cell(head[i], header: true) }
            ForEach(rows.indices, id: \.self) { r in
                ForEach(head.indices, id: \.self) { i in
                    cell(rows[r][i], header: false)
                        .padding(.top, 1)
                        .overlay(alignment: .top) {
                            Color.white.opacity(0.11).frame(height: 1).allowsHitTesting(false)
                        }
                }
            }
        }
    }

    private func cell(_ value: String, header: Bool) -> some View {
        Text(verbatim: value)
            .font(.system(size: 13, weight: header ? .medium : .regular))
            .foregroundColor(header ? VantaPalette.rgb(154, 154, 158) : VantaPalette.gray(236))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 3)
            .padding(.vertical, 5)
    }
}

/// Measure each column once, then propose the same widths to every row.
/// The parser pads short rows to the header width (1...8 columns).
private struct OpenUITableLayout: Layout {
    let columns: Int
    /// Widest run per column that shouldn't be split (CJK breaks anywhere).
    let minimums: [CGFloat]

    static func longestWords(head: [String], rows: [[String]]) -> [CGFloat] {
        head.indices.map { column -> CGFloat in
            let cells = [head[column]] + rows.map { column < $0.count ? $0[column] : "" }
            var widest: CGFloat = 0
            for (row, cell) in cells.enumerated() {
                let font = UIFont.systemFont(ofSize: 13, weight: row == 0 ? .medium : .regular)
                let words = cell.split(whereSeparator: {
                    $0.isWhitespace || ($0.unicodeScalars.first?.value ?? 0) >= 0x2E80
                })
                for word in words {
                    let width = (String(word) as NSString).size(withAttributes: [.font: font]).width
                    widest = max(widest, width.rounded(.up))
                }
            }
            return widest
        }
    }

    func makeCache(subviews: Subviews) -> [CGFloat] {
        var widths = Array(repeating: CGFloat.zero, count: columns)
        guard columns > 0 else { return widths }
        for (i, cell) in subviews.enumerated() {
            let column = i % columns
            widths[column] = max(widths[column], cell.sizeThatFits(.unspecified).width)
        }
        return widths
    }

    private func fit(_ natural: [CGFloat], to available: CGFloat) -> [CGFloat] {
        Self.columnWidths(natural, minimums: minimums, to: available)
    }

    // vanta-table-fit:begin (run by scripts/vanta/Check.swift; keep Foundation-only)
    static func columnWidths(_ natural: [CGFloat], minimums: [CGFloat], to available: CGFloat) -> [CGFloat] {
        let columns = natural.count
        let total = natural.reduce(0, +)
        let width = available.isFinite ? max(0, available) : total
        guard columns > 0 else { return [] }
        let equal = width / CGFloat(columns)
        if total <= 0 { return Array(repeating: equal, count: columns) }
        if width >= total { return natural.map { width * $0 / total } }
        // Each column keeps its longest unbreakable word plus the 3pt insets.
        let floors = natural.indices.map { i -> CGFloat in
            let word = i < minimums.count ? minimums[i] : 0
            return min(natural[i], max(19, word + 6))
        }
        let floorSum = floors.reduce(0, +)
        // Too many long words for this width: narrow only the widest columns,
        // so one URL can't crush its short neighbours below a glyph.
        if floorSum >= width {
            var widths = floors, remaining = width, left = columns
            for i in floors.indices.sorted(by: { floors[$0] < floors[$1] }) {
                widths[i] = min(floors[i], remaining / CGFloat(left))
                remaining -= widths[i]
                left -= 1
            }
            return widths
        }
        let extra = natural.indices.map { natural[$0] - floors[$0] }
        let demand = extra.reduce(0, +)
        guard demand > 0 else { return Array(repeating: equal, count: columns) }
        return natural.indices.map { floors[$0] + (width - floorSum) * extra[$0] / demand }
    }
    // vanta-table-fit:end

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout [CGFloat]) -> CGSize {
        let widths = fit(cache, to: proposal.width ?? cache.reduce(0, +))
        let height = arrange(subviews, widths: widths, origin: nil)
        return CGSize(width: widths.reduce(0, +), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout [CGFloat]) {
        _ = arrange(subviews, widths: fit(cache, to: bounds.width), origin: bounds.origin)
    }

    private func arrange(_ cells: Subviews, widths: [CGFloat], origin: CGPoint?) -> CGFloat {
        guard !widths.isEmpty else { return 0 }
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for (i, cell) in cells.enumerated() {
            let column = i % widths.count
            if column == 0 {
                x = 0
                y += rowHeight
                rowHeight = 0
            }
            let proposal = ProposedViewSize(width: widths[column], height: nil)
            rowHeight = max(rowHeight, cell.sizeThatFits(proposal).height)
            if let origin {
                cell.place(at: CGPoint(x: origin.x + x, y: origin.y + y), anchor: .topLeading, proposal: proposal)
            }
            x += widths[column]
        }
        return y + rowHeight
    }
}

struct OpenUIBars: View {
    let labels: [String]
    let values: [Double]
    let texts: [String]

    var body: some View {
        let top = max(values.max() ?? 1, 1)
        HStack(alignment: .bottom, spacing: 7) {
            ForEach(values.indices, id: \.self) { i in
                let height = CGFloat((max(values[i], 0) / top * 96).rounded())
                VStack(spacing: 5) {
                    Text(verbatim: texts[i])
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundColor(VantaPalette.gray(212))
                        .frame(height: 15)
                    OpenUITentacle(index: i)
                        .frame(height: height)
                        .padding(.bottom, 1)
                        .overlay(alignment: .bottom) { Color.white.opacity(0.09).frame(height: 1) }
                        .accessibilityHidden(true)
                    Text(verbatim: labels[i])
                        .font(.system(size: 12))
                        .foregroundColor(VantaPalette.gray(170))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.top, 9)
    }
}

struct OpenUIFollowUps: View {
    let items: [String]
    let onFollowUp: (String) -> Void

    var body: some View {
        OpenUIFlow(spacing: 6) {
            ForEach(items.indices, id: \.self) { i in
                Button { onFollowUp(items[i]) } label: { Text(verbatim: items[i]) }
                    .buttonStyle(OpenUICapsuleStyle())
            }
        }
    }
}

private struct OpenUICapsuleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .circular)
        let normal = LinearGradient(colors: [VantaPalette.gray(25), VantaPalette.gray(9)],
                                    startPoint: UnitPoint(x: 0.25, y: 0.07),
                                    endPoint: UnitPoint(x: 0.75, y: 0.93))
        let fill = configuration.isPressed ? AnyShapeStyle(VantaPalette.gray(38)) : AnyShapeStyle(normal)
        return configuration.label
            .font(.system(size: 13))
            .foregroundColor(VantaPalette.gray(236))
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(minHeight: 41)
            .background(shape.fill(fill))
            .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            .contentShape(shape)
    }
}

private struct OpenUIFlow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrange(width: bounds.width, subviews).frames
        for (view, f) in zip(subviews, frames) {
            view.place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY),
                       proposal: ProposedViewSize(f.size))
        }
    }

    private func arrange(width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            if size.width > width {
                size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            }
            if x > 0 && x + size.width > width {
                x = 0
                y += line + spacing
                line = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            widest = max(widest, x + size.width)
            x += size.width + spacing
            line = max(line, size.height)
        }
        return (frames, CGSize(width: widest, height: y + line))
    }
}
