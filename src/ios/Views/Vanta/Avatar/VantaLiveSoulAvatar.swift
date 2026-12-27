import SwiftUI

// 聊天头部用：只有正在运行的那一轮按状态切换，其余显示待机图。需要环境里有 AIChatViewModel。
struct VantaLiveSoulAvatar: View {
    @ObservedObject var message: ChatMessage
    let icon: String
    let size: CGFloat
    let sparkleGradient: LinearGradient?
    @EnvironmentObject private var vm: AIChatViewModel

    init(message: ChatMessage, icon: String, size: CGFloat, sparkleGradient: LinearGradient? = nil) {
        self.message = message
        self.icon = icon
        self.size = size
        self.sparkleGradient = sparkleGradient
    }

    private var isRunning: Bool {
        guard vm.isProcessing else { return false }
        let last = vm.messages.last { item in
            if case .assistant = item.role { return true }
            return false
        }
        return last?.id == message.id
    }

    var body: some View {
        if isRunning, let block = message.blocks.last {
            VantaBlockSoulAvatar(message: message, block: block, icon: icon,
                                 size: size, sparkleGradient: sparkleGradient)
        } else {
            VantaSoulAvatar(state: isRunning ? .thinking : .idle, icon: icon,
                            size: size, sparkleGradient: sparkleGradient)
        }
    }
}

// 单独订阅最后一块：工具状态变化只发布在 AssistantBlock 上。
private struct VantaBlockSoulAvatar: View {
    let message: ChatMessage
    @ObservedObject var block: AssistantBlock
    let icon: String
    let size: CGFloat
    let sparkleGradient: LinearGradient?

    private var state: VantaSoulState {
        let toolRunning = message.blocks.contains { item in
            switch item.toolStatus {
            case .streaming, .running: return true
            default: return false
            }
        }
        if toolRunning { return .tool }
        if message.isAwaitingModelResponse || block.kind == .thinking { return .thinking }
        return .idle
    }

    var body: some View {
        VantaSoulAvatar(state: state, icon: icon, size: size, sparkleGradient: sparkleGradient)
    }
}
