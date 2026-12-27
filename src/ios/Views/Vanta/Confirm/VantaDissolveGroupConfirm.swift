import SwiftUI

/// 解散分组的深黑确认框。不删除任何会话，只把它们移回主列表。
struct VantaDissolveGroupConfirm: ViewModifier {
    @Binding var folder: ChatFolder?
    let memberCount: (String) -> Int
    let onDissolve: (ChatFolder) -> Void

    func body(content: Content) -> some View {
        content
            .overlay {
                if let target = folder {
                    VantaConfirmDialog(
                        title: AppLocalized("Dissolve Group?"),
                        message: String(format: AppLocalized("%lld sessions will move back to the main list. No session will be deleted."),
                                        memberCount(target.id)),
                        confirmLabel: AppLocalized("Dissolve"),
                        cancelLabel: AppLocalized("Cancel"),
                        onConfirm: {
                            onDissolve(target)
                            folder = nil
                        },
                        onCancel: { folder = nil })
                }
            }
    }
}
