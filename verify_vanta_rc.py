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
lacks("Views/Vanta/OpenUI/OpenUIParser.swift", "return nodes.flatMap", "do not flatten user-authored cards")
lacks("Views/ContentView/ContentView+Navigation.swift", "VantaUndercurrent.shared.play", "session navigation has no CPU overlay")
lacks("Views/ContentView/ContentView+SessionList.swift", "VantaUndercurrent.shared.play", "wide selection has no CPU overlay")
def read(rel):
    f = ROOT / rel
    return f.read_text() if f.is_file() else ''

compact, _, split = read('Views/ContentView/ContentView+SessionList.swift').partition('private var splitList: some View')
for label, part in [('home', compact), ('wide', split)]:
    checks.append((label + ' list surface', '.background(VantaChatBackdrop())' in part and '.scrollContentBackground(.hidden)' in part and '.modifier(SplitColumnSurface())' not in part))
settings = read('Views/Settings/SettingsSheet.swift').partition('.navigationTitle("Settings")')[0]
checks.append(('settings: all eight sections styled inside list', settings.count('.listRowBackground(VantaSettingsRowSurface())') == 8))
checks.append(('settings icons: no remaining colored circles', 'in: Circle()' not in settings and '.circle.fill"' not in settings))
for page in ['Settings/ToolsSettingsView', 'Providers/ProviderInstancesView']:
    code = read('Views/' + page + '.swift')
    checks.append((page + ' styled sections and reveal', '.listRowBackground(VantaSettingsRowSurface())' in code and '.vantaPageBackdrop()' in code and '.overlay { VantaPageReveal() }' in code))
checks.append(('composer and inner glow share V6 outline', read('Views/Chat/AIChatView/Composer/ComposerSurface.swift').count('VantaComposerOutline') == 2))
checks.append(('fixture simulator-only', '#if DEBUG && targetEnvironment(simulator)' in read('Views/Vanta/VantaFixtures.swift')))
checks.append(('UI journey required before IPA', 'needs: ui' in read('../../.github/workflows/vanta-build.yml') and 'testHomeSettingsChat' in read('MinisUITests/VantaJourneyTests.swift')))
has('Views/Settings/SettingsSheet.swift', '.vantaPageBackdrop()', 'settings has V6 field backdrop')
has("Views/ContentView/Sidebar/SessionRow.swift", "VantaAvatarSurface", "session avatars have V6 surface")
panel = read('Views/Vanta/Base/VantaPanelDetails.swift')
checks.append(('settings glyph -> 26pt cut surface', 'VantaSettingsGlyph(symbol:' in settings and 'VantaSettingsIconSurface()' in panel and 'width: 26, height: 26' in panel and 'clipShape(VantaDiscCut())' in read('Views/Vanta/Base/VantaChromeSurfaces.swift')))
checks.append(('core image bundled', (ROOT / 'Assets.xcassets/VantaCore.imageset/VantaCore.png').is_file() and 'Image("VantaCore")' in read('Views/Vanta/Base/VantaChromeSurfaces.swift')))
has("Views/ContentView/ContentView+SidebarToolbar.swift", "pendingSettingsTarget = .soul", "home title can open Soul")

bad = [label for label, ok in checks if not ok]
for label, ok in checks:
    print(("PASS" if ok else "FAIL") + " " + label)
raise SystemExit(1 if bad else 0)
