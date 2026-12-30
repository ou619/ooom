#if DEBUG && targetEnvironment(simulator)
import Foundation

/// Only an explicitly opted-in, empty simulator. Never send a request or use a provider.
extension ChatStore {
    /// Long chat for scroll timing; added once, only when asked for.
    fileprivate func insertVantaLongRows() {
        let existing = listSessions()
        if existing.contains(where: { $0.title == "V6 Long" }) { return }
        guard existing.count == 2, Set(existing.map(\.title)) == ["V6 Cards", "V6 Plain"] else {
            NSLog("VANTA_LONG fixture skipped, sessions=%d", existing.count)
            return
        }
        let sid = createSession(modelId: "", title: "V6 Long").id
        let start = Date().addingTimeInterval(-120)
        appendMessages((0..<60).map { i -> RawMessage in
            let isUser = i % 2 == 0
            let text = isUser ? "Offline example \(i)" : (i % 6 == 1 ? VantaFixtures.cards : "Plain response marker \(i)")
            return RawMessage(id: String(format: "1A000000-0000-4000-8000-%012d", i), sessionId: sid,
                              role: isUser ? .user : .assistant, parts: [.text(text)],
                              createdAt: start.addingTimeInterval(Double(i)))
        })
    }

    fileprivate func insertVantaFixtureRows() {
        guard listSessions().isEmpty else { return }
        for (title, reply) in [("V6 Plain", "Plain response marker"), ("V6 Cards", VantaFixtures.cards)] {
            let sid = createSession(modelId: "", title: title).id
            let now = Date()
            let n = title == "V6 Cards" ? 2 : 1
            var rows = [
                RawMessage(id: "3A000000-0000-4000-8000-00000000000\(n)", sessionId: sid, role: .user,
                           parts: [.text("Offline example")], createdAt: now.addingTimeInterval(-1)),
                RawMessage(id: "7C000000-0000-4000-8000-00000000000\(n)", sessionId: sid, role: .assistant,
                           parts: [.text(reply)], createdAt: now)
            ]
            if title == "V6 Cards" {
                rows.insert(contentsOf: [
                    RawMessage(id: "B5000000-0000-4000-8000-00000000000\(n)", sessionId: sid, role: .assistant,
                               parts: [VantaFixtures.toolParts[0]], createdAt: now.addingTimeInterval(-0.6)),
                    RawMessage(id: "E1000000-0000-4000-8000-00000000000\(n)", sessionId: sid, role: .user,
                               parts: [VantaFixtures.toolParts[1]], createdAt: now.addingTimeInterval(-0.3))
                ], at: 1)
            }
            appendMessages(rows)
        }
    }
}

enum VantaFixtures {
    static func prepareIfRequested() async {
        guard ProcessInfo.processInfo.arguments.contains("--vanta-ui-fixture") else { return }
        await ChatStore.shared.insertVantaFixtureRows()
        if ProcessInfo.processInfo.arguments.contains("--vanta-long-fixture") {
            await ChatStore.shared.insertVantaLongRows()
        }
        if let arg = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("--vanta-scroll-dump=") }) {
            let name = URL(fileURLWithPath: String(arg.dropFirst("--vanta-scroll-dump=".count))).lastPathComponent
            ScrollMetricsRecorder.shared.setEnabled(true)
            ScrollMetricsRecorder.shared.startAutoDump(named: name)
        }
    }

    static let toolParts: [ContentPart] = [
        .toolUse(ToolUse(toolUseId: "vanta-tool-1", name: "shell_execute",
                         input: #"{"command":"git diff --stat"}"#,
                         description: "按模块汇总本周更新", thoughtSignature: nil)),
        .toolResult(ToolResult(toolUseId: "vanta-tool-1", output: "3 files changed", success: true,
                               mediaRef: nil, snapshot: nil, pageURL: nil, status: "success"))
    ]

    static let cards = """
    ```openui
    root = Stack([sum, tbl, use, ask])
    sum = Card("本周更新", [t1])
    t1 = SummaryNote("工具调用、记忆管理、稳定性三处有变化。")
    tbl = Card("逐项对比", [table])
    table = CompareTable(["模块", "变化", "影响"], [["工具", "连续调用可折叠", "聊天更短"], ["记忆", "跨会话检索改进", "重复变少"], ["稳定", "恢复时不丢状态", "长任务稳"]])
    use = Card("Token 用量（示例）", [bar])
    bar = Bars(["周一", "周二", "周三", "周四", "周五"], [12, 19, 9, 27, 16], "k")
    ask = FollowUps(["展开工具调用", "记忆改了哪里", "列出修复项"])
    ```
    """
}
#endif
