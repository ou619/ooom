from pathlib import Path

ROOT = Path(__file__).parent / "src/ios"
checks = []
def has(rel, text, label):
    ok = text in (ROOT / rel).read_text()
    checks.append((label, ok))

def lacks(rel, text, label):
    ok = text not in (ROOT / rel).read_text()
    checks.append((label, ok))

has("Views/Vanta/OpenUI/OpenUIPrompt.swift", "root = Stack([summaryCard, tableCard, barsCard, next])", "V6 OpenUI uses separate cards")
lacks("Views/Vanta/OpenUI/OpenUIParser.swift", "return nodes.map { node -> OpenUINode in", "bare OpenUI nodes are not wrapped")
has("Views/Vanta/OpenUI/OpenUIParser.swift", "return nodes.flatMap", "parser returns explicit node structure")
lacks("Views/ContentView/ContentView+Navigation.swift", "VantaUndercurrent.shared.play", "session navigation has no CPU overlay")
lacks("Views/ContentView/ContentView+SessionList.swift", "VantaUndercurrent.shared.play", "wide selection has no CPU overlay")
has("Views/ContentView/ContentView+SessionList.swift", ".background(VantaChatBackdrop())", "home list has V6 field backdrop")
has("Views/Settings/SettingsSheet.swift", ".listRowBackground(Color.clear)", "settings rows expose V6 field backdrop")
has("Views/Settings/SettingsSheet.swift", ".background(VantaChatBackdrop())", "settings has V6 field backdrop")
has("Views/ContentView/ContentView+SessionList.swift", ".background(VantaChatBackdrop())", "wide sidebar has V6 field backdrop")
has("Views/ContentView/Sidebar/SessionRow.swift", "VantaAvatarSurface", "session avatars have V6 surface")
has("Views/Settings/SettingsSheet.swift", "VantaSettingsIconSurface", "settings icons have V6 surface")
has("Views/ContentView/ContentView+SidebarToolbar.swift", "SoulIconView(icon: SoulDiag.metadataForUI", "home title uses soul icon")

bad = [label for label, ok in checks if not ok]
for label, ok in checks:
    print(("PASS" if ok else "FAIL") + " " + label)
raise SystemExit(1 if bad else 0)
