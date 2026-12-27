import SwiftUI
import UIKit

/// 把确认框放进独立窗口，让它盖住导航栏。
struct VantaOverlayWindow<Overlay: View>: UIViewRepresentable {
    private let isPresented: Bool
    private let overlay: () -> Overlay

    init(isPresented: Bool, @ViewBuilder overlay: @escaping () -> Overlay) {
        self.isPresented = isPresented
        self.overlay = overlay
    }

    @MainActor
    final class Coordinator {
        var window: UIWindow?
        var host: UIHostingController<Overlay>?
        weak var previousKey: UIWindow?

        func close() {
            guard let shown = window else { return }
            shown.isHidden = true
            previousKey?.makeKey()
            window = nil
            host = nil
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let anchor = UIView()
        anchor.isUserInteractionEnabled = false
        return anchor
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        let box = context.coordinator
        guard isPresented else {
            box.close()
            return
        }
        if let host = box.host {
            host.rootView = overlay()
            return
        }
        guard let scene = uiView.window?.windowScene else { return }
        let host = UIHostingController(rootView: overlay())
        host.view.backgroundColor = .clear
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert - 1
        window.overrideUserInterfaceStyle = .dark
        window.rootViewController = host
        box.previousKey = uiView.window
        box.window = window
        box.host = host
        window.makeKeyAndVisible()
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.close()
    }
}
