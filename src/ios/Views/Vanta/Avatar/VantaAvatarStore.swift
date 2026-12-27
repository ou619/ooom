import ImageIO
import SwiftUI
import UIKit

// 本机头像文件：会话头像、思考中与用工具两张状态图。待机图仍走 SOUL.md 的 icon。
// 只落本机 Application Support，不进数据库、应用内同步和应用内备份。

enum VantaSoulState: String, CaseIterable {
    case idle, thinking, tool
}

enum VantaAvatarKey {
    case session(String)
    case soul(VantaSoulState)
    /// 待机动图，按对应静态图标的内容认领。
    case idleAnimation(icon: String)

    var fileName: String {
        switch self {
        case .idleAnimation(let icon):
            var hash: UInt64 = 0xcbf29ce484222325
            for byte in icon.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100000001b3 }
            return "soul-idle-" + String(hash, radix: 16)
        case .session(let id):
            let safe = id.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
            return "session-" + safe
        case .soul(let state):
            return "soul-" + state.rawValue
        }
    }
}

enum VantaAvatarError: Error {
    case tooLarge
    case unreadable
}

final class VantaAvatarStore: ObservableObject {
    static let shared = VantaAvatarStore()
    static let maxBytes = 4 * 1024 * 1024

    @Published private(set) var revision = 0
    private var cache: [String: UIImage] = [:]
    private var missing: Set<String> = []

    private let directory: URL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("VantaAvatars", isDirectory: true)

    private func url(_ key: VantaAvatarKey) -> URL {
        directory.appendingPathComponent(key.fileName)
    }

    func image(_ key: VantaAvatarKey) -> UIImage? {
        let name = key.fileName
        if let hit = cache[name] { return hit }
        if missing.contains(name) { return nil }
        let fileURL = url(key)
        guard let data = try? Data(contentsOf: fileURL), let image = Self.decode(data) else {
            if !FileManager.default.fileExists(atPath: fileURL.path) { missing.insert(name) }
            return nil
        }
        cache[name] = image
        return image
    }

    @MainActor
    func save(_ data: Data, for key: VantaAvatarKey) throws {
        guard data.count <= Self.maxBytes else { throw VantaAvatarError.tooLarge }
        guard let image = Self.decode(data) else { throw VantaAvatarError.unreadable }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url(key), options: .atomic)
        cache[key.fileName] = image
        missing.remove(key.fileName)
        revision += 1
    }

    @MainActor
    func remove(_ key: VantaAvatarKey) throws {
        let fileURL = url(key)
        if FileManager.default.fileExists(atPath: fileURL.path) {
            try FileManager.default.removeItem(at: fileURL)
        }
        cache[key.fileName] = nil
        missing.insert(key.fileName)
        revision += 1
    }

    // GIF 最多取约 60 帧，每帧缩到 168 像素，避免列表里占用过多内存。
    private static func decode(_ data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let isGIF = (CGImageSourceGetType(source) as String?) == "com.compuserve.gif"
        let count = isGIF ? CGImageSourceGetCount(source) : 1
        guard count > 0 else { return nil }
        let step = max(1, (count + 59) / 60)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 168
        ]
        var frames: [UIImage] = []
        var duration = 0.0
        for index in 0..<count {
            if isGIF { duration += delay(source, index) }
            guard index % step == 0,
                  let frame = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary)
            else { continue }
            frames.append(UIImage(cgImage: frame))
        }
        if frames.count > 1 { return UIImage.animatedImage(with: frames, duration: duration) }
        return frames.first
    }

    private static func delay(_ source: CGImageSource, _ index: Int) -> Double {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let value = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
            ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
        return value < 0.02 ? 0.1 : value
    }
}

// SwiftUI 的 Image 不播放动图，这里用 UIImageView。
struct VantaAvatarImage: UIViewRepresentable {
    let image: UIImage
    var reduceMotion = false

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        let shown = reduceMotion ? (image.images?.first ?? image) : image
        if view.image !== shown { view.image = shown }
    }
}
