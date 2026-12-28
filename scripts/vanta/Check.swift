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
        print("PASS: parser, fixture, prompt, mixed markdown and rejection cases")
    }
}
