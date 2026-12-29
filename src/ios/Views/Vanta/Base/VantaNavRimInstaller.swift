import SwiftUI
import UIKit

/// 细丝作为图层挂在导航栏上，按钮本身不动。
struct VantaNavRimInstaller: UIViewRepresentable {
    /// V6：首页 .control 传 0.77。
    var film: Double = 1.02

    func makeUIView(context: Context) -> Probe {
        let view = Probe()
        view.film = film
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: Probe, context: Context) {
        view.film = film
        view.setNeedsLayout()
    }

    final class Probe: UIView {
        var film: Double = 1.02
        private static let layerName = "vantaNavRim"
        private weak var bar: UINavigationBar?
        private var mine: [CALayer] = []

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil {
                mine.forEach { $0.removeFromSuperlayer() }
                mine = []
            } else {
                schedule()
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            schedule()
        }

        /// 布局后补一次，转场结束再补一次；不逐帧。
        private func schedule() {
            for delay in [0.0, 0.45] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.refresh() }
            }
        }

        private func clear() {
            bar?.layer.sublayers?.filter { $0.name == Self.layerName }.forEach { $0.removeFromSuperlayer() }
        }

        private var navigation: UINavigationController? {
            var responder: UIResponder? = self
            while let r = responder {
                if let nav = (r as? UIViewController)?.navigationController { return nav }
                responder = r.next
            }
            return nil
        }

        private func refresh() {
            guard window != nil else { return }
            guard let nav = navigation else {
                #if DEBUG
                NSLog("VANTA_NAVRIM nav=nil found=0 drawn=0")
                #endif
                return
            }
            let target = nav.navigationBar
            bar = target
            clear()
            let scale = traitCollection.displayScale
            let inSheet = nav.presentingViewController != nil
            for control in controls(in: target) {
                let frame = control.convert(control.bounds, to: target)
                guard frame.width >= 32, frame.width <= 194, frame.height >= 15, frame.height < 64 else { continue }
                // V6：首页居中的 .identity 不画丝。
                if film < 1, abs(frame.midX - target.bounds.midX) < 8 { continue }
                let rim = VantaNavRim(name: control.accessibilityLabel ?? "nav-\(Int(frame.minX))",
                                      film: film, ink: ink(in: control, of: control), inSheet: inSheet)
                guard let image = rim.image(frame.size, scale: scale) else { continue }
                let layer = CALayer()
                layer.name = Self.layerName
                layer.contents = image.cgImage
                layer.contentsScale = scale
                layer.frame = frame.insetBy(dx: -VantaNavRim.pad, dy: -VantaNavRim.pad)
                target.layer.addSublayer(layer)
                mine = mine.filter { $0.superlayer != nil } + [layer]
            }
            #if DEBUG
            let found = controls(in: target)
            for control in found {
                let frame = control.convert(control.bounds, to: target)
                NSLog("VANTA_NAVRIM control=%@ frame=%@", String(describing: type(of: control)), NSCoder.string(for: frame))
            }
            let layers = target.layer.sublayers ?? []
            let drawn = layers.filter { $0.name == Self.layerName }.count
            let firstRim = layers.firstIndex { $0.name == Self.layerName } ?? -1
            let lastOther = layers.lastIndex { $0.name != Self.layerName } ?? -1
            NSLog("VANTA_NAVRIM found=%d drawn=%d inSheet=%d firstRim=%d lastOther=%d", found.count, drawn, inSheet ? 1 : 0, firstRim, lastOther)
            let rimName = Self.layerName
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak target] in
                guard let later = target?.layer.sublayers else { return }
                let count = later.filter { $0.name == rimName }.count
                let first = later.firstIndex { $0.name == rimName } ?? -1
                let other = later.lastIndex { $0.name != rimName } ?? -1
                NSLog("VANTA_NAVRIM later drawn=%d firstRim=%d lastOther=%d", count, first, other)
            }
            #endif
        }

        private func controls(in view: UIView) -> [UIControl] {
            view.subviews.flatMap { child -> [UIControl] in
                guard !child.isHidden, child.alpha > 0.01 else { return [] }
                if let control = child as? UIControl { return [control] }
                return controls(in: child)
            }
        }

        private func ink(in view: UIView, of control: UIView) -> [CGRect] {
            view.subviews.flatMap { child -> [CGRect] in
                if child is UILabel || child is UIImageView {
                    return [child.convert(child.bounds, to: control)]
                }
                return ink(in: child, of: control)
            }
        }
    }
}
