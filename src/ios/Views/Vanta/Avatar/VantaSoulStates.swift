import PhotosUI
import SwiftUI

// 按状态显示灵魂头像：没单独设置的状态沿用待机图（SOUL.md 的 icon）。
struct VantaSoulAvatar: View {
    let state: VantaSoulState
    let icon: String
    let size: CGFloat
    let sparkleGradient: LinearGradient?
    @ObservedObject private var store = VantaAvatarStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(state: VantaSoulState, icon: String, size: CGFloat, sparkleGradient: LinearGradient? = nil) {
        self.state = state
        self.icon = icon
        self.size = size
        self.sparkleGradient = sparkleGradient
    }

    /// 先取本状态单独设的图，没有就用待机动图。
    private var picture: UIImage? {
        if state != .idle, let own = store.image(.soul(state)) { return own }
        guard SoulIconImage.isDataURI(icon) else { return nil }
        return store.image(.idleAnimation(icon: icon))
    }

    var body: some View {
        if let image = picture {
            VantaAvatarImage(image: image, reduceMotion: reduceMotion)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        } else if let sparkleGradient {
            SoulIconView(icon: icon, size: size, sparkleGradient: sparkleGradient,
                         cornerRadius: size * 0.22)
        } else {
            SoulIconView(icon: icon, size: size)
        }
    }
}

struct VantaSoulStatesSection: View {
    let idleIcon: String

    var body: some View {
        Section {
            VantaSoulStateRow(state: .thinking, title: "思考中", idleIcon: idleIcon)
                .vantaPanelEnds(.top, seed: 14)
            VantaSoulStateRow(state: .tool, title: "用工具", idleIcon: idleIcon)
                .vantaPanelEnds(.bottom, seed: 14)
        } header: {
            Text("状态头像")
                .vantaPanelInk()
        } footer: {
            Text("待机图就是上面的图标。没单独设置的状态沿用待机。这两张选完即保存，只存本机。")
                .vantaPanelInk()
        }
    }
}

private struct VantaSoulStateRow: View {
    let state: VantaSoulState
    let title: String
    let idleIcon: String
    @ObservedObject private var store = VantaAvatarStore.shared
    @State private var item: PhotosPickerItem?
    @State private var errorText: String?

    var body: some View {
        HStack(spacing: 12) {
            VantaSoulAvatar(state: state, icon: idleIcon, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let errorText {
                    Text(errorText)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            Spacer(minLength: 0)
            PhotosPicker("选图片", selection: $item, matching: .images,
                         preferredItemEncoding: .current)
                .buttonStyle(.borderless)
            if store.image(.soul(state)) != nil {
                Button("恢复", role: .destructive) { reset() }
                    .buttonStyle(.borderless)
            }
        }
        .onChange(of: item) { newItem in
            guard let newItem else { return }
            Task { await apply(newItem) }
        }
    }

    @MainActor
    private func apply(_ picked: PhotosPickerItem) async {
        defer { item = nil }
        do {
            guard let data = try await picked.loadTransferable(type: Data.self) else {
                throw VantaAvatarError.unreadable
            }
            try store.save(data, for: .soul(state))
            errorText = nil
        } catch VantaAvatarError.tooLarge {
            errorText = "只收 4 MB 以内的图片或 GIF"
        } catch {
            errorText = "图片没能保存"
        }
    }

    @MainActor
    private func reset() {
        do {
            try store.remove(.soul(state))
            errorText = nil
        } catch {
            errorText = "没能恢复默认"
        }
    }
}
