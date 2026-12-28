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
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(VantaPalette.rgb(233, 234, 236))
            .frame(width: 26, height: 26)
            .background(VantaSettingsIconSurface())
            .accessibilityHidden(true)
    }
}

/// Apply on each section, never on List itself. Horizontal shading joins across rows.
struct VantaSettingsRowSurface: View {
    var body: some View {
        LinearGradient(colors: [VantaPalette.gray(31, 0.82), VantaPalette.gray(20, 0.78)],
                       startPoint: .leading, endPoint: .trailing)
            .overlay(alignment: .leading) { Color.white.opacity(0.07).frame(width: 1) }
            .overlay(alignment: .trailing) { Color.white.opacity(0.07).frame(width: 1) }
            .overlay { VantaGroupDust() }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Shared V6 contour for the composer and its inner usage glow.
struct VantaComposerOutline: Shape {
    func path(in rect: CGRect) -> Path {
        let large = min(28, min(rect.width, rect.height) / 2)
        let small = min(17, large)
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
