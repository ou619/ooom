import SwiftUI

/// 多按钮的深黑确认框。点任一按钮先收起，再执行动作。
struct VantaActionConfirm: ViewModifier {
    @Binding var isPresented: Bool
    let title: String
    let message: String
    let primary: VantaDialogAction
    var others: [VantaDialogAction] = []
    var onCancel: () -> Void = {}

    func body(content: Content) -> some View {
        content.background {
            VantaOverlayWindow(isPresented: isPresented) { dialog() }
        }
    }

    private func closing(_ action: @escaping () -> Void) -> () -> Void {
        {
            isPresented = false
            action()
        }
    }

    private func dialog() -> VantaConfirmDialog {
        var view = VantaConfirmDialog(title: title,
                                      message: message,
                                      confirmLabel: primary.label,
                                      cancelLabel: AppLocalized("Cancel"),
                                      onConfirm: closing(primary.run),
                                      onCancel: closing(onCancel))
        view.danger = primary.destructive
        view.extras = others.map {
            VantaDialogAction(label: $0.label, destructive: $0.destructive, run: closing($0.run))
        }
        return view
    }
}
