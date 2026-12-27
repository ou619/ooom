import Foundation

/// 告诉模型怎么写 openui 代码块。语法须与 OpenUIParser 一致；内容固定，避免打乱提示词缓存。
enum OpenUIPrompt {
    static let section = "\n\n" + """
    Rich cards: when structured display would help, add one fenced block that starts with ```openui and ends with ```. \
    Use plain Markdown for everything else. The root should put each major card in its own Card(...), and keep FollowUps outside those cards:
    root = Stack([summaryCard, tableCard, barsCard, next])
    summaryCard = Card("Title", [note])
    tableCard = Card("Comparison", [table])
    barsCard = Card("Usage", [bars])
    note = SummaryNote("One or two sentences.")
    table = CompareTable(["Item", "Change"], [["A", "faster"]])
    bars = Bars(["Mon", "Tue"], [12, 19])
    next = FollowUps(["Show details"])
    Do not wrap a bare SummaryNote, CompareTable, or Bars in another Card. Strings use double quotes. Limits: table up to 8 columns and 50 rows; Bars needs the same number of labels \
    and plain numbers, up to 24; FollowUps 1 to 8 items. You provide content only; the app decides all styling.
    """
}
