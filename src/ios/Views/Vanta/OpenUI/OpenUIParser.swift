import Foundation

indirect enum OpenUINode {
    case summary(String)
    case table(head: [String], rows: [[String]])
    case bars(labels: [String], values: [Double], texts: [String])
    case followUps([String])
    case card(title: String, children: [OpenUINode])
}

struct OpenUISegment {
    let raw: String
    let program: String?   // nil 表示普通 Markdown
    let closed: Bool
}

enum OpenUIDocument {
    static func containsOpenUI(_ text: String) -> Bool {
        segments(text).contains { $0.program != nil }
    }

    static func segments(_ source: String) -> [OpenUISegment] {
        let text = source.replacingOccurrences(of: "\r\n", with: "\n")
        var out: [OpenUISegment] = []
        var plain: [Substring] = []
        var block: [Substring] = []
        var inBlock = false
        var outer: (mark: Character, run: Int)? = nil

        func flush() {
            let s = plain.joined(separator: "\n")
            if !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                out.append(OpenUISegment(raw: s, program: nil, closed: true))
            }
            plain = []
        }
        func emit(closed: Bool) {
            let body = block.dropFirst().dropLast(closed ? 1 : 0)
            out.append(OpenUISegment(raw: block.joined(separator: "\n"),
                                     program: body.joined(separator: "\n"),
                                     closed: closed))
            block = []
        }

        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let t = line.trimmingCharacters(in: .whitespaces)
            if inBlock {
                block.append(line)
                if t == "```" { emit(closed: true); inBlock = false }
                continue
            }
            let mark = t.first
            let run = t.prefix { $0 == mark }.count
            let isFence = (mark == "`" || mark == "~") && run >= 3
            if let o = outer {
                if mark == o.mark && run >= o.run && run == t.count { outer = nil }
            } else if t == "```openui" {
                flush()
                inBlock = true
                block = [line]
                continue
            } else if isFence, let m = mark {
                outer = (m, run)
            }
            plain.append(line)
        }
        if inBlock { emit(closed: false) }
        flush()
        return out
    }

    /// strict 为 true 时任何错误都返回 nil；流式中途只取已写完整的语句。
    static func parse(_ source: String, strict: Bool) -> [OpenUINode]? {
        guard source.utf8.count <= 20_000 else { return nil }
        var parser = OpenUIParser(source)
        let (env, order, complete) = parser.program()
        if strict && !complete { return nil }
        var builder = OpenUIBuilder(env: env, strict: strict)
        var nodes: [OpenUINode] = []
        if let root = env["root"] {
            nodes = builder.build(root, ["root"])
        } else {
            var used = Set<String>()
            env.values.forEach { $0.collectRefs(into: &used) }
            for name in order where !used.contains(name) {
                if let value = env[name] { nodes += builder.build(value, [name]) }
            }
        }
        if builder.failed || nodes.isEmpty { return nil }
        // V6 只在模型明确写 Card(...) 时画卡片。
        // 兼容旧提示词把摘要、表格、柱图塞进同一张 Card 的输出：
        // 每个主要组件拆成独立卡片，避免把整段回复压成“副卡片”。
        return nodes.flatMap { node in
            guard case .card(let title, let children) = node,
                  children.count > 1,
                  children.allSatisfy({
                      switch $0 {
                      case .summary, .table, .bars: return true
                      default: return false
                      }
                  }) else { return [node] }
            return children.enumerated().map { index, child in
                .card(title: index == 0 ? title : "", children: [child])
            }
        }
    }
}

private indirect enum OpenUIValue {
    case string(String)
    case number(Double, String)
    case array([OpenUIValue])
    case call(String, [OpenUIValue])
    case ref(String)

    func collectRefs(into set: inout Set<String>) {
        switch self {
        case .ref(let name): set.insert(name)
        case .array(let items): items.forEach { $0.collectRefs(into: &set) }
        case .call(_, let args): args.forEach { $0.collectRefs(into: &set) }
        default: break
        }
    }
}

private struct OpenUIParser {
    private let chars: [Character]
    private var i = 0

    init(_ source: String) { chars = Array(source) }

    mutating func program() -> ([String: OpenUIValue], [String], Bool) {
        var env: [String: OpenUIValue] = [:]
        var order: [String] = []
        while true {
            skip()
            if i >= chars.count { return (env, order, true) }
            guard let name = identifier(), eat("="), let v = value(0) else {
                return (env, order, false)
            }
            if env[name] == nil { order.append(name) }
            env[name] = v
        }
    }

    private mutating func skip() {
        while i < chars.count, chars[i].isWhitespace { i += 1 }
    }

    private mutating func eat(_ c: Character) -> Bool {
        skip()
        guard i < chars.count, chars[i] == c else { return false }
        i += 1
        return true
    }

    private mutating func identifier() -> String? {
        skip()
        guard i < chars.count, chars[i].isLetter || chars[i] == "_" else { return nil }
        let start = i
        while i < chars.count, chars[i].isLetter || chars[i].isNumber || chars[i] == "_" { i += 1 }
        return String(chars[start..<i])
    }

    private mutating func value(_ depth: Int) -> OpenUIValue? {
        skip()
        guard depth < 16, i < chars.count else { return nil }
        let c = chars[i]
        if c == "\"" { return string() }
        if c == "[" {
            i += 1
            return list("]", depth).map { OpenUIValue.array($0) }
        }
        if c == "-" || c.isNumber { return number() }
        guard let name = identifier() else { return nil }
        if eat("(") { return list(")", depth).map { OpenUIValue.call(name, $0) } }
        return .ref(name)
    }

    private mutating func list(_ end: Character, _ depth: Int) -> [OpenUIValue]? {
        var items: [OpenUIValue] = []
        while !eat(end) {
            if !items.isEmpty {
                guard eat(",") else { return nil }
                if eat(end) { break }
            }
            guard let v = value(depth + 1) else { return nil }
            items.append(v)
        }
        return items
    }

    private mutating func number() -> OpenUIValue? {
        let start = i
        i += 1
        while i < chars.count, chars[i].isNumber || chars[i] == "." { i += 1 }
        let raw = String(chars[start..<i])
        guard let n = Double(raw), n.isFinite else { return nil }
        return .number(n, raw)
    }

    private mutating func string() -> OpenUIValue? {
        i += 1
        var s = ""
        while i < chars.count {
            let c = chars[i]
            i += 1
            if c == "\"" { return .string(s) }
            guard c == "\\" else { s.append(c); continue }
            guard i < chars.count else { return nil }
            let e = chars[i]
            i += 1
            switch e {
            case "n": s.append("\n")
            case "t": s.append("\t")
            case "u":
                guard i + 4 <= chars.count,
                      let code = UInt32(String(chars[i..<i + 4]), radix: 16) else { return nil }
                s.unicodeScalars.append(Unicode.Scalar(code) ?? "\u{FFFD}")
                i += 4
            default: s.append(e)
            }
        }
        return nil
    }
}

private struct OpenUIBuilder {
    let env: [String: OpenUIValue]
    let strict: Bool
    var failed = false
    private var budget = 1000

    init(env: [String: OpenUIValue], strict: Bool) {
        self.env = env
        self.strict = strict
    }

    private mutating func fail() {
        if strict { failed = true }
    }

    // 缺引用、循环引用、超预算都返回 nil
    private mutating func resolve(_ value: OpenUIValue, _ seen: inout Set<String>) -> OpenUIValue? {
        var v = value
        while case .ref(let name) = v {
            guard seen.insert(name).inserted, let next = env[name] else { return nil }
            v = next
        }
        budget -= 1
        return budget >= 0 ? v : nil
    }

    private mutating func items(_ v: OpenUIValue, _ seen: Set<String>) -> [OpenUIValue]? {
        var s = seen
        if case .array(let a)? = resolve(v, &s) { return a }
        return nil
    }

    private mutating func text(_ v: OpenUIValue, _ seen: Set<String>) -> String? {
        var s = seen
        switch resolve(v, &s) {
        case .string(let t)?: return t
        case .number(_, let raw)?: return raw
        default: return nil
        }
    }

    private mutating func texts(_ v: OpenUIValue, _ seen: Set<String>) -> [String]? {
        guard let list = items(v, seen) else { return nil }
        var out: [String] = []
        for item in list {
            guard let t = text(item, seen) else { return nil }
            out.append(t)
        }
        return out
    }

    private mutating func children(_ v: OpenUIValue, _ seen: Set<String>) -> [OpenUINode] {
        guard let list = items(v, seen) else { fail(); return [] }
        var out: [OpenUINode] = []
        for item in list { out += build(item, seen) }
        return out
    }

    mutating func build(_ value: OpenUIValue, _ path: Set<String>) -> [OpenUINode] {
        var seen = path
        guard seen.count < 16, let v = resolve(value, &seen),
              case .call(let name, let args) = v else { fail(); return [] }
        switch (name, args.count) {
        case ("Stack", 1):
            return children(args[0], seen)
        case ("Card", 2):
            guard let title = text(args[0], seen) else { break }
            let kids = children(args[1], seen)
            return kids.isEmpty ? [] : [.card(title: title, children: kids)]
        case ("SummaryNote", 1):
            guard let s = text(args[0], seen) else { break }
            return [.summary(s)]
        case ("CompareTable", 2):
            guard let head = texts(args[0], seen), (1...8).contains(head.count),
                  let list = items(args[1], seen), list.count <= 50 else { break }
            var rows: [[String]] = []
            for item in list {
                guard let row = texts(item, seen), row.count <= head.count else { fail(); return [] }
                rows.append(row + Array(repeating: "", count: head.count - row.count))
            }
            return [.table(head: head, rows: rows)]
        case ("Bars", 2):
            guard let labels = texts(args[0], seen), let list = items(args[1], seen),
                  labels.count == list.count, (1...24).contains(list.count) else { break }
            var values: [Double] = []
            var raws: [String] = []
            for item in list {
                var s = seen
                guard case .number(let n, let raw)? = resolve(item, &s) else { fail(); return [] }
                values.append(n)
                raws.append(raw)
            }
            return [.bars(labels: labels, values: values, texts: raws)]
        case ("FollowUps", 1):
            guard let q = texts(args[0], seen), (1...8).contains(q.count) else { break }
            return [.followUps(q)]
        default:
            break
        }
        fail()
        return []
    }
}
