import SwiftUI
import UIKit

/// 清空对话的深黑确认框。单独成一个 modifier，聊天页只挂这一层。
struct VantaClearChatConfirm: ViewModifier {
    @Binding var isPresented: Bool
    let onConfirm: () -> Void

    func body(content: Content) -> some View {
        content
            .background {
                VantaOverlayWindow(isPresented: isPresented) {
                    VantaConfirmDialog(
                        title: AppLocalized("Clear Chat"),
                        message: AppLocalized("All messages in this session will be permanently deleted."),
                        confirmLabel: AppLocalized("Clear"),
                        cancelLabel: AppLocalized("Cancel"),
                        onConfirm: {
                            isPresented = false
                            onConfirm()
                        },
                        onCancel: { isPresented = false })
                }
            }
            .onChange(of: isPresented) { shown in
                if shown {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                                    to: nil, from: nil, for: nil)
                }
            }
    }
}
