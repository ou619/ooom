import SwiftUI

/// 停止任务的深黑确认框；停不停仍由 ChatSendButton 判断。
struct VantaStopConfirm: ViewModifier {
    @Binding var isPresented: Bool
    let title: String
    let message: String
    let confirmLabel: String
    let cancelLabel: String
    let onConfirm: () -> Void

    func body(content: Content) -> some View {
        content.background {
            VantaOverlayWindow(isPresented: isPresented) {
                VantaConfirmDialog(
                    title: title,
                    message: message,
                    confirmLabel: confirmLabel,
                    cancelLabel: cancelLabel,
                    onConfirm: {
                        isPresented = false
                        onConfirm()
                    },
                    onCancel: { isPresented = false })
            }
        }
    }
}
