import SwiftUI

struct VantaDialogAction {
    let label: String
    var destructive: Bool = false
    let run: () -> Void
}

/// V6 深黑确认框。作为全屏覆盖层使用，出现与消失由调用侧控制。
struct VantaConfirmDialog: View {
    let title: String
    let message: String
    let confirmLabel: String
    let cancelLabel: String
    let onConfirm: () -> Void
    let onCancel: () -> Void
    var danger: Bool = true
    var extras: [VantaDialogAction] = []

    @State private var openedAt = Date()

    init(title: String, message: String, confirmLabel: String, cancelLabel: String,
         onConfirm: @escaping () -> Void, onCancel: @escaping () -> Void) {
        self.title = title
        self.message = message
        self.confirmLabel = confirmLabel
        self.cancelLabel = cancelLabel
        self.onConfirm = onConfirm
        self.onCancel = onCancel
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .opacity(0.25)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)

                LinearGradient(stops: [
                    .init(color: .black.opacity(0.5), location: 0),
                    .init(color: .black.opacity(0.67), location: 0.45),
                    .init(color: .black.opacity(0.51), location: 1)
                ], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .accessibilityHidden(true)

                ViewThatFits(in: .vertical) {
                    card
                    ScrollView(showsIndicators: false) { card }
                }
                .frame(width: max(0, min(292, proxy.size.width - 68)))
                // 托丝在壳之上、文字之下，避免压字
                .background(VantaCrown(openedAt: openedAt))
                .background(VantaShellBackground().shadow(color: .black.opacity(0.67), radius: 18, x: 0, y: 20))
                .padding(.vertical, 45)
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onCancel)
    }

    private func row(_ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: label)
                .foregroundColor(VantaPalette.gray(238))
                .frame(maxWidth: .infinity, minHeight: 46)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var card: some View {
        VStack(spacing: 0) {
            VantaConfirmCrest()
                .padding(.bottom, 11)
            Text(verbatim: title)
                .font(.headline)
                .foregroundColor(VantaPalette.gray(250))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: message)
                .font(.subheadline)
                .lineSpacing(3)
                .foregroundColor(VantaPalette.gray(189))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 3)
                .padding(.top, 9)
                .padding(.bottom, 21)
            ForEach(extras.indices, id: \.self) { i in
                row(extras[i].label, extras[i].run)
            }
            if danger {
                Button(role: .destructive, action: onConfirm) {
                    Text(verbatim: confirmLabel)
                }
                .buttonStyle(VantaDangerButtonStyle())
                .padding(.bottom, 6)
            } else {
                row(confirmLabel, onConfirm)
            }
            Button(role: .cancel, action: onCancel) {
                Text(verbatim: cancelLabel)
                    .foregroundColor(VantaPalette.gray(189))
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 20)
        .padding(.horizontal, 18)
        .padding(.bottom, 10)
    }
}
