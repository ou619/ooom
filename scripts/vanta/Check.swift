import Foundation

@main
struct VantaParserCheck {
    static func shapes(_ program: String) -> [String] {
        guard let nodes = OpenUIDocument.parse(program, strict: true) else { return [] }
        return nodes.map { describe($0) }
    }

    static func describe(_ node: OpenUINode) -> String {
        switch node {
        case .card(_, let children): return "card(" + children.map { describe($0) }.joined(separator: ",") + ")"
        case .summary: return "note"
        case .table: return "table"
        case .bars: return "bars"
        case .followUps: return "next"
        }
    }

    static func main() throws {
        let original = try String(contentsOfFile: "src/ios/Views/Vanta/VantaFixtures.swift", encoding: .utf8)
        let fixture = original.components(separatedBy: "```openui")[1].components(separatedBy: "```")[0]
        let example = OpenUIPrompt.section.components(separatedBy: "\n").filter { $0.contains(" = ") && !$0.contains("statements") }.joined(separator: "\n")
        let expected = ["card(note)", "card(table)", "card(bars)", "next"]
        precondition(shapes(fixture) == expected, "V6 order")
        precondition(shapes(example) == expected, "actual prompt example")
        precondition(shapes(#"root = Card("合计", [SummaryNote("甲"), SummaryNote("乙")])"#) == ["card(note,note)"])
        precondition(shapes(#"root = Stack([SummaryNote("Hello"), Bars(["A"],[1])])"#) == ["note", "bars"])
        let fenced = "```openui\n" + fixture + "\n```"
        let parts = OpenUIDocument.segments("start\n" + fenced + "\nend")
        precondition(parts.count == 3 && parts[0].raw == "start" && parts[2].raw == "end")
        precondition(parts[1].closed && shapes(parts[1].program ?? "") == expected)
        precondition(!OpenUIDocument.containsOpenUI("````markdown\n" + fenced + "\n````"))
        precondition(!OpenUIDocument.containsOpenUI("normal **Markdown**"))
        precondition(shapes("root = Stack([root])").isEmpty)
        precondition(shapes(#"root = Bars(["one"], [1,2])"#).isEmpty)
        precondition(shapes("root = Unknown()").isEmpty)
        precondition(shapes(#"root = Bars(["A"], [1], "k")"#) == ["bars"], "bar unit")
        func tableRows(_ program: String) -> [[String]]? {
            guard let nodes = OpenUIDocument.parse(program, strict: true), nodes.count == 1,
                  case .table(_, let rows) = nodes[0] else { return nil }
            return rows
        }
        precondition(tableRows(#"root = CompareTable(["A"], [])"#)?.isEmpty == true, "1 column, no rows")
        precondition(tableRows(#"root = CompareTable(["1","2","3","4","5","6","7","8"], [["中文mixed"], []])"#)
                     == [["中文mixed"] + Array(repeating: "", count: 7), Array(repeating: "", count: 8)], "8 columns, short and empty rows")
        precondition(shapes(#"root = CompareTable(["1","2","3","4","5","6","7","8","9"], [])"#).isEmpty, "9 columns")
        precondition(shapes(#"root = CompareTable(["A"], [["x","y"]])"#).isEmpty, "long row")
        try checkTableWidths()
        print("PASS: parser, fixture, prompt, mixed markdown, rejection and table width cases")
    }

    /// Cuts the shipping width algorithm out of OpenUIViews.swift and runs it.
    static func checkTableWidths() throws {
        let source = try String(contentsOfFile: "src/ios/Views/Vanta/OpenUI/OpenUIViews.swift", encoding: .utf8)
        let head = source.components(separatedBy: "// vanta-table-fit:begin")
        precondition(head.count == 2, "table fit begin marker")
        let tail = head[1].components(separatedBy: "// vanta-table-fit:end")
        precondition(tail.count == 2, "table fit end marker")
        let block = String(tail[0].drop(while: { $0 != "\n" }))
        let cases = #"""
        let cases: [(String, [CGFloat], [CGFloat])] = [
            ("1 column", [40], [26]),
            ("1 column long url", [900], [894]),
            ("8 columns", Array(repeating: 60, count: 8), Array(repeating: 40, count: 8)),
            ("8 long words", Array(repeating: 500, count: 8), Array(repeating: 480, count: 8)),
            ("empty rows", [0, 0, 0], [0, 0, 0]),
            ("short beside url", [32, 1200, 19], [26, 1190, 0]),
            ("mixed CJK and latin", [45, 260, 90], [26, 70, 0])
        ]
        for (name, natural, minimums) in cases {
            for available: CGFloat in [-10, 0, 1, 100, 152, 288, 320, 390, 2000] {
                let widths = Table.columnWidths(natural, minimums: minimums, to: available)
                precondition(widths.count == natural.count, name)
                precondition(widths.allSatisfy { $0.isFinite && $0 >= 0 }, name)
                precondition(widths.reduce(0, +) <= max(0, available) + 0.001, "\(name) @ \(available)")
            }
        }
        let narrow = Table.columnWidths([32, 1200, 19], minimums: [26, 1190, 0], to: 288)
        precondition(narrow[0] >= 19 && narrow[2] >= 19, "url crushed short columns")
        """#
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("vanta-table-\(UUID().uuidString).swift")
        try ("import Foundation\nenum Table {\n" + block + "\n}\n" + cases).write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        let run = Process()
        run.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        run.arguments = ["swift", file.path]
        try run.run()
        run.waitUntilExit()
        precondition(run.terminationStatus == 0, "table widths")
    }
}
