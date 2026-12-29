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
            .overlay(alignment: .leading) { Color.white.opacity(0.07).frame(width: 1) }
            .overlay(alignment: .trailing) { Color.white.opacity(0.07).frame(width: 1) }
            .overlay { VantaGroupDust() }
            .clipShape(UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(
                topLeading: top, bottomLeading: bottom, bottomTrailing: bottom, topTrailing: top)))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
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
