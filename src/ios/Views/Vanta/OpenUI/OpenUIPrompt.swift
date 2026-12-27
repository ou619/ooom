import Foundation

/// 告诉模型怎么写 openui 代码块。语法须与 OpenUIParser 一致；内容固定，避免打乱提示词缓存。
enum OpenUIPrompt {
    static let section = "\n\n" + """
    Rich cards: when a comparison table, a small bar chart or a few follow-up suggestions would help, \
    you may add a fenced block that starts with a line ```openui and ends with a line ```. \
    Use plain Markdown for everything else. Inside the block write only `name = value` statements, no comments:
    root = Stack([card, next])
    card = Card("Title", [note, table, bars])
    note = SummaryNote("One or two sentences.")
    table = CompareTable(["Item", "Change"], [["A", "faster"]])
    bars = Bars(["Mon", "Tue"], [12, 19])
    next = FollowUps(["Show details"])
    Strings use double quotes. Limits: table up to 8 columns and 50 rows; Bars needs the same number of labels \
    and plain numbers, up to 24; FollowUps 1 to 8 items. You provide content only; the app decides all styling.
    """
}
