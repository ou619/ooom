import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// 会话长按菜单里的头像项。只带会话 ID，不让列表行持有状态。
struct VantaSessionAvatarMenuItems: View {
    let sessionId: String
    @ObservedObject private var store = VantaAvatarStore.shared

    init(sessionId: String) {
        self.sessionId = sessionId
    }

    // 草稿行可能还带草稿 ID，统一换成真实会话 ID。
    private var realId: String {
        SessionActivityTracker.shared.draftAliases[sessionId] ?? sessionId
    }

    var body: some View {
        Button {
            VantaSessionAvatarPicker.shared.present(sessionId: realId)
        } label: {
            Label("会话头像", systemImage: "person.crop.circle")
        }
        if VantaAvatarStore.shared.image(.session(realId)) != nil {
            Button {
                VantaSessionAvatarPicker.shared.reset(sessionId: realId)
            } label: {
                Label("恢复默认头像", systemImage: "arrow.uturn.backward")
            }
        }
    }
}

@MainActor
final class VantaSessionAvatarPicker: NSObject, PHPickerViewControllerDelegate {
    static let shared = VantaSessionAvatarPicker()
    private var sessionId: String?

    func present(sessionId: String) {
        self.sessionId = sessionId
        var config = PHPickerConfiguration()
        config.filter = .images
        config.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        // 等长按菜单收起再弹出。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            self.topController()?.present(picker, animated: true)
        }
    }

    func reset(sessionId: String) {
        do {
            try VantaAvatarStore.shared.remove(.session(sessionId))
        } catch {
            show("没能恢复默认")
        }
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        let id = sessionId
        sessionId = nil
        picker.dismiss(animated: true)
        guard let id, let provider = results.first?.itemProvider else { return }
        let type = provider.hasItemConformingToTypeIdentifier(UTType.gif.identifier)
            ? UTType.gif.identifier : UTType.image.identifier
        provider.loadDataRepresentation(forTypeIdentifier: type) { data, _ in
            Task { @MainActor in self.store(data, for: id) }
        }
    }

    private func store(_ data: Data?, for id: String) {
        do {
            guard let data else { throw VantaAvatarError.unreadable }
            try VantaAvatarStore.shared.save(data, for: .session(id))
        } catch VantaAvatarError.tooLarge {
            show("只收 4 MB 以内的图片或 GIF")
        } catch {
            show("图片没能保存")
        }
    }

    private func show(_ message: String) {
        let alert = UIAlertController(title: message, message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .cancel))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            self.topController()?.present(alert, animated: true)
        }
    }

    private func topController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        return top
    }
}
