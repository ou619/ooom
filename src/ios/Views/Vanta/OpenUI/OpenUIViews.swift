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
            ForEach(nodes.indices, id: \.self) { i in
                OpenUINodeView(node: nodes[i], seed: i, onFollowUp: onFollowUp)
            }
        } else {
            markdown(s.raw)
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
            ForEach(children.indices, id: \.self) { i in
                OpenUINodeView(node: children[i], seed: seed + i, onFollowUp: onFollowUp)
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OpenUICardSurface())
        .background {
            if let form { OpenUIStrands(form: form, seed: seed) }
        }
        .padding(.vertical, 17)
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
        Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                ForEach(head.indices, id: \.self) { i in cell(head[i], header: true) }
            }
            ForEach(rows.indices, id: \.self) { r in
                Color.white.opacity(0.11)
                    .frame(height: 1)
                    .gridCellUnsizedAxes(.horizontal)
                GridRow {
                    ForEach(rows[r].indices, id: \.self) { i in cell(rows[r][i], header: false) }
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
