//
//  SettingsSheet.swift
//  Minis - home screen (session list, navigation, settings entry)
//
//  The settings screen presented from the home toolbar: its navigation
//  destinations and the top-level list linking to every settings page.
//
//  Map of the ContentView files: ContentView/ContentView.swift.
//

import SwiftUI

// MARK: - Settings Sheet

private enum SettingsDestination: Hashable {
    case providers
    case providerDetail(instanceId: String)
    case modelGroups
    case modelGroupDetail(groupId: String)
    case usage
    case skills
    // [T-ios-assistant-header-open-soul]
    case soul
    // [T-tools-master-switch]
    case tools
    case memory
    case storage
    case mountedFolders
    case sharedFolders
    case logs
    case appearance
    case background
    case about
    case permissions
    case environments
    // [T-net-ios-phase2]
    case network
    // [T-ios-network-section]
    case tailscale
    case proxies
    case proxyDetail(proxyId: String)
    case containerDns
    // [T-mcp-oauth-deeplink]
    case mcpIntegrations
    case mcpServerDetail(serverId: String)
}

/// 设置行右侧小字：14pt、等宽数字、#a6a8aa、单行省略。
private struct SettingsRowValue: View {
    let text: String
    let maxWidth: CGFloat
    @ScaledMetric(relativeTo: .subheadline) private var size: CGFloat = 14

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: size).monospacedDigit())
            .foregroundStyle(VantaPalette.rgb(166, 168, 170))
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: maxWidth, alignment: .trailing)
    }
}

struct SettingsSheet: View {
    @Binding var showTerminal: Bool
    @AppStorage("appearanceMode") private var appearanceMode: Int = 0
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var deepLink = DeepLinkCoordinator.shared
    @State private var navPath = NavigationPath()
    @State private var showFeedbackDialog = false
    // 设置页右侧小字的数据源（样板 VANTA-chart.html 1805 至 1814 行）。
    @ObservedObject private var envVars = EnvVarStore.shared
    @ObservedObject private var skillStore = SkillStore.shared
    @AppStorage(AgentToolSwitch.browser.key) private var browserEnabled: Bool = AgentToolSwitch.browser.defaultValue
    @AppStorage(UserAskSettings.enabledKey) private var userAskEnabled: Bool = UserAskSettings.defaultEnabled
    @State private var soulName = ""
    @State private var listWidth: CGFloat = 0

    var body: some View {
        NavigationStack(path: $navPath) {
            List {
                Section {
                    NavigationLink {
                        ProviderInstancesView()
                    } label: {
                        settingsRow("Manage Providers", symbol: "key")
                    }
                    .accessibilityIdentifier("vanta.settings.providers")
                    .vantaPanelEnds(.top, seed: 1)

                    NavigationLink {
                        ModelGroupsView()
                    } label: {
                        settingsRow("Model Groups", symbol: "gearshape")
                    }

                    NavigationLink {
                        UsageStatsView()
                    } label: {
                        settingsRow("Token Usage", symbol: "chart.line.uptrend.xyaxis")
                    }
                    .vantaPanelEnds(.bottom, seed: 1)
                } header: {
                    Text("LLM Providers")
                        .vantaPanelInk()
                } footer: {
                    Text("Configure which models the agent uses, manage API keys & OAuth for each provider, and create model groups for fallback or load balancing.")
                        .vantaPanelInk()
                }
                .listRowBackground(VantaSettingsRowSurface())

                Section(header: Text("Appearance").vantaPanelInk()) {
                    NavigationLink {
                        AppearanceSettingsView()
                    } label: {
                        valueRow(Text("Appearance"), symbol: "paintbrush.fill", value: "潜流")
                    }
                    .vantaPanelEnds(.vertical, seed: 2)
                }
                .listRowBackground(VantaSettingsRowSurface())

                Section(header: Text("Agent Runtime").vantaPanelInk()) {
                    // [T-tools-granular-switches] First row: per-tool switches.
                    NavigationLink {
                        ToolsSettingsView()
                    } label: {
                        valueRow(Text(AppLocalized("Agent Tools")), symbol: "wrench.and.screwdriver.fill", value: toolsValue)
                    }
                    .accessibilityIdentifier("vanta.settings.tools")
                    .vantaPanelEnds(.top, seed: 3)
                    // [T-sub-agents-v1] Directly under Agent Tools: the two pages
                    // are the tool surface (which tools exist) and the delegation
                    // surface (who runs a delegated task), so they read as a pair.
                    NavigationLink {
                        HelperSettingsView()
                    } label: {
                        Label {
                            Text(AppLocalized("Sub Agents"))
                        } icon: {
                            VantaSettingsGlyph(symbol: HelperAccent.glyph)
                        }
                    }
                    NavigationLink {
                        SkillsManagementView()
                    } label: {
                        valueRow(Text("Skills"), symbol: "puzzlepiece.extension", value: skillsValue)
                    }
                    NavigationLink {
                        SoulSettingsView()
                    } label: {
                        valueRow(Text("Soul"), symbol: "sparkles", value: soulName)
                    }
                    NavigationLink {
                        MemoryManagementView()
                    } label: {
                        Label {
                            Text("Memory")
                        } icon: {
                            VantaSettingsGlyph(symbol: "brain.head.profile")
                        }
                    }
                    NavigationLink {
                        MCPIntegrationsView()
                    } label: {
                        Label {
                            Text("MCP Integrations")
                        } icon: {
                            VantaSettingsGlyph(symbol: "square.stack.3d.up")
                        }
                    }
                    NavigationLink {
                        EnvironmentVariablesView()
                    } label: {
                        valueRow(Text("Environment Variables"), symbol: "terminal", value: envVarValue)
                    }
                    .vantaPanelEnds(.bottom, seed: 3)
                }
                .listRowBackground(VantaSettingsRowSurface())

                Section(header: Text("Storage").vantaPanelInk()) {
                    NavigationLink {
                        StorageManagementView()
                    } label: {
                        Label {
                            Text("Storage")
                        } icon: {
                            VantaSettingsGlyph(symbol: "archivebox")
                        }
                    }
                    .vantaPanelEnds(.top, seed: 4)
                    NavigationLink {
                        SharedFoldersSettingsView()
                    } label: {
                        Label {
                            Text("Shared Folders")
                        } icon: {
                            VantaSettingsGlyph(symbol: "folder.fill.badge.person.crop")
                        }
                    }
                    NavigationLink {
                        MountedFoldersSettingsView()
                    } label: {
                        Label {
                            // [FIX-261024-07] Red dot while a mount needs its
                            // folder re-selected (new device / restored backup).
                            HStack {
                                Text("Mount External Folders")
                                Spacer()
                                MountReauthorizationDot()
                            }
                        } icon: {
                            VantaSettingsGlyph(symbol: "externaldrive.badge.plus")
                        }
                    }
                    if #available(iOS 17.0, *) {
                        NavigationLink {
                            // v2 is the default sync engine; legacy v1
                            // settings page is unreachable from here.
                            CloudSyncSettingsV2View()
                        } label: {
                            Label {
                                Text("iCloud Sync")
                            } icon: {
                                VantaSettingsGlyph(symbol: "icloud")
                            }
                        }
                    }
                    NavigationLink {
                        BackupAndRestoreView()
                    } label: {
                        Label {
                            // Not just "Backup": this screen is both halves of
                            // the feature, and on a new device restore is the
                            // only one the user is looking for.
                            Text("Backup & Restore")
                        } icon: {
                            // arrow.triangle.2.circlepath reads as a round trip
                            // rather than a one-way export.
                            VantaSettingsGlyph(symbol: "arrow.triangle.2.circlepath")
                        }
                    }
                    .vantaPanelEnds(.bottom, seed: 4)
                }
                .listRowBackground(VantaSettingsRowSurface())

                // [T-net-ios-phase2] Built-in Tailscale + proxies.
                // [T-ios-network-section] Its own section below Storage (it
                // was one "Network" row in Agent Runtime): routing, proxies,
                // Tailscale, and the Shell Container's DNS, which the Rootfs
                // Management page also keeps.
                Section(header: Text("Network").vantaPanelInk()) {
                    NavigationLink(value: SettingsDestination.network) {
                        settingsRow("Network Routing", symbol: "network")
                    }
                    .vantaPanelEnds(.top, seed: 5)
                    NavigationLink(value: SettingsDestination.proxies) {
                        settingsRow("Proxies", symbol: "arrow.triangle.branch")
                    }
                    NavigationLink(value: SettingsDestination.tailscale) {
                        settingsRow("Tailscale", symbol: "point.3.connected.trianglepath.dotted")
                    }
                    NavigationLink(value: SettingsDestination.containerDns) {
                        settingsRow("Shell Container DNS", symbol: "server.rack")
                    }
                    // [FEAT-261019-10] minis-bonjour on/off (default on).
                    LocalDiscoveryToggle()
                    .vantaPanelEnds(.bottom, seed: 5)
                }
                .listRowBackground(VantaSettingsRowSurface())

                Section(header: Text("Permissions").vantaPanelInk()) {
                    NavigationLink {
                        OffloadPermissionSettingsView()
                    } label: {
                        Label {
                            Text("Permissions")
                        } icon: {
                            VantaSettingsGlyph(symbol: "lock.shield")
                        }
                    }
                    .vantaPanelEnds(BiometricAuth.isAvailable ? .top : .vertical, seed: 6)
                    if BiometricAuth.isAvailable {
                        NavigationLink {
                            FaceIDProtectionSettingsView()
                        } label: {
                            Label {
                                Text("\(BiometricAuth.biometryDisplayName) Protection")
                            } icon: {
                                // Match SF Symbol to the device's actual sensor — Touch ID
                                // devices showed a Face ID glyph here before.
                                VantaSettingsGlyph(symbol: BiometricAuth.biometryIconName)
                            }
                        }
                        .vantaPanelEnds(.bottom, seed: 6)
                    }
                }
                .listRowBackground(VantaSettingsRowSurface())

                Section(header: Text("Logs").vantaPanelInk()) {
                    NavigationLink {
                        LogManagementView()
                    } label: {
                        Label {
                            Text("Logs")
                        } icon: {
                            VantaSettingsGlyph(symbol: "doc.text")
                        }
                    }
                    .vantaPanelEnds(.vertical, seed: 7)
                }
                .listRowBackground(VantaSettingsRowSurface())

                Section(header: Text("About").vantaPanelInk()) {
                    NavigationLink {
                        AboutView()
                    } label: {
                        Label {
                            Text("About Minis")
                        } icon: {
                            VantaSettingsGlyph(symbol: "info")
                        }
                    }
                    .vantaPanelEnds(.top, seed: 8)
                    Link(destination: URL(string: "https://openminis.github.io/privacy-policy.html")!) {
                        Label {
                            Text("Privacy Policy")
                        } icon: {
                            VantaSettingsGlyph(symbol: "hand.raised")
                        }
                    }
                    Button {
                        showFeedbackDialog = true
                    } label: {
                        Label {
                            Text("Feedback")
                        } icon: {
                            VantaSettingsGlyph(symbol: "bubble.left.and.bubble.right.fill")
                        }
                    }
                    .vantaPanelEnds(.bottom, seed: 8)
                    .foregroundStyle(.primary)
                    .confirmationDialog("Feedback", isPresented: $showFeedbackDialog, titleVisibility: .visible) {
                        Button("Report a Bug (GitHub)") {
                            if let url = Self.makeBugReportURL() { UIApplication.shared.open(url) }
                        }
                        Button("Feedback (Telegram)") {
                            if let url = URL(string: "https://t.me/+2NzhOJuzRyI1YmM1") { UIApplication.shared.open(url) }
                        }
                        Button("Feedback (Email)") {
                            if let url = Self.makeFeedbackEmailURL() { UIApplication.shared.open(url) }
                        }
                        Button("Cancel", role: .cancel) {}
                    }
                }
                .listRowBackground(VantaSettingsRowSurface())

            }
            .vantaPanelOverlay()
            .vantaPageBackdrop()
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("vanta.settings.done")
                }
            }
            .navigationDestination(for: SettingsDestination.self) { dest in
                switch dest {
                case .providers:
                    ProviderInstancesView()
                case .providerDetail(let id):
                    ProviderInstanceDetailView(instanceId: id)
                case .modelGroups:
                    ModelGroupsView()
                case .modelGroupDetail(let id):
                    ModelGroupDetailView(groupId: id)
                case .usage:
                    UsageStatsView()
                case .skills:
                    SkillsManagementView()
                case .soul:
                    SoulSettingsView()
                case .tools:
                    ToolsSettingsView()
                case .memory:
                    MemoryManagementView()
                case .storage:
                    StorageManagementView()
                case .mountedFolders:
                    MountedFoldersSettingsView()
                case .sharedFolders:
                    SharedFoldersSettingsView()
                case .logs:
                    // Pull a one-shot tab hint from the deep link router
                    // (e.g. `?tab=config-audit`). LogManagementView clears
                    // its local state independently; the published value
                    // here is consumed once and reset to nil.
                    LogManagementView(initialTab: deepLink.pendingLogsTab ?? "logs")
                        .onAppear { deepLink.pendingLogsTab = nil }
                case .appearance:
                    AppearanceSettingsView()
                case .background:
                    EnhancedBackgroundSettingsView()
                case .about:
                    AboutView()
                case .environments:
                    EnvironmentVariablesView()
                case .network:
                    NetworkSettingsView(page: .routing)
                case .tailscale:
                    NetworkSettingsView(page: .tailscale)
                case .proxies:
                    NetworkSettingsView(page: .proxies)
                case .proxyDetail(let proxyId):
                    NetworkSettingsView(page: .proxies, initialEditProxyId: proxyId)
                case .containerDns:
                    ContainerDnsSettingsView()
                case .permissions:
                    OffloadPermissionSettingsView()
                // [T-mcp-oauth-deeplink] Detail = the list view told to open
                // the server's edit sheet on appear; a deleted/unknown server
                // just lands on the list (no crash, sensible fallback).
                case .mcpIntegrations:
                    MCPIntegrationsView()
                case .mcpServerDetail(let serverId):
                    MCPIntegrationsView(initialEditServerId: serverId)
                }
            }
            .onAppear {
                applyPendingDeepLink()
                // Legacy flags — kept so older call sites keep working.
                if deepLink.showEnvironmentVariables {
                    navPath.append(SettingsDestination.environments)
                    deepLink.showEnvironmentVariables = false
                }
                if deepLink.showPermissions {
                    navPath.append(SettingsDestination.permissions)
                    deepLink.showPermissions = false
                }
                // Restore the user's location after a language-change rebuild.
                // AppearanceSettingsView's language picker writes this flag
                // right before flipping `appLanguage`, knowing the root
                // `.id(appLanguage)` will tear the whole tree down. ContentView
                // re-opens the sheet on re-mount; here we push back to the
                // destination so the user lands where they were, now rendered
                // in the new language.
                if let dest = UserDefaults.standard.string(forKey: "pendingSettingsReopen") {
                    UserDefaults.standard.removeObject(forKey: "pendingSettingsReopen")
                    switch dest {
                    case "appearance":
                        navPath.append(SettingsDestination.appearance)
                    default:
                        break
                    }
                }
            }
            .onChange(of: deepLink.pendingSettingsTarget) { _ in
                applyPendingDeepLink()
            }
            // 右侧小字：Soul 名称随改名、首次解锁刷新；量列表宽度给小字限宽。
            .onAppear { reloadSoulName() }
            .onReceive(NotificationCenter.default.publisher(for: .soulMdChanged).receive(on: RunLoop.main)) { _ in
                reloadSoulName()
            }
            .onReceive(NotificationCenter.default.publisher(for: AppLifecycle.protectedDataDidBecomeAvailable).receive(on: RunLoop.main)) { _ in
                reloadSoulName()
            }
            .background(GeometryReader { geo in
                Color.clear
                    .onAppear { listWidth = geo.size.width }
                    .onChange(of: geo.size.width) { listWidth = $0 }
            })
        }
        // V6 呼吸开关：挂在 NavigationStack 外层，子页面一起生效。
        .toggleStyle(VantaBreathToggleStyle())
        .tint(VantaPalette.rgb(227, 230, 231))
        // [FEAT-261105-11] Mirrored in Arabic / Persian; a no-op otherwise.
        .settingsLayoutDirection()
        .preferredColorScheme(.dark)
        .appFontScale()
    }

    private func reloadSoulName() {
        let name = (SoulStore.load()?.metadata.name ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        soulName = name.isEmpty ? SoulMetadata.default.name : name
    }

    /// nil = 受保护数据还没读到，不显示（避免误报 0）。
    private var envVarValue: String? {
        envVars.waitingForProtectedData ? nil : "\(envVars.entries.count)"
    }

    private var skillsValue: String? {
        let skills = skillStore.skills
        if skills.isEmpty && !ProtectedDataGate.isAvailable { return nil }
        return "\(skills.filter(\.isEnabled).count) / \(skills.count)"
    }

    private var toolsValue: String {
        "\([browserEnabled, userAskEnabled].filter { $0 }.count) / 2"
    }

    private func valueRow(_ title: Text, symbol: String, value: String?) -> some View {
        Label {
            HStack(spacing: 0) {
                title.layoutPriority(1)
                Spacer(minLength: 10)
                if let value {
                    // 样板最宽占整行 39%；32 是列表左右边距的估值。
                    SettingsRowValue(text: value, maxWidth: max(0, listWidth - 32) * 0.39)
                }
            }
        } icon: {
            VantaSettingsGlyph(symbol: symbol)
        }
    }

    private func settingsRow(_ title: LocalizedStringKey, symbol: String) -> some View {
        Label {
            Text(title)
        } icon: {
            VantaSettingsGlyph(symbol: symbol)
        }
    }

    /// Translate `DeepLinkCoordinator.pendingSettingsTarget` into a
    /// NavigationStack push and clear the pending value. Called from
    /// `onAppear` (cold-start deep link) and `onChange` (deep link
    /// arriving while the sheet is already open).
    ///
    /// `.environments` keeps its existing prefill semantics — the
    /// environments view consumes `pendingEnvVarCreate` separately on
    /// appear, so we only have to navigate here.
    private func applyPendingDeepLink() {
        guard let target = deepLink.pendingSettingsTarget else { return }
        // Reset path so deep links are predictable: a deep link always
        // lands on the requested destination as the only stack entry,
        // not on top of whatever the user was browsing earlier.
        navPath = NavigationPath()
        switch target {
        case .home:
            break // already at Settings root
        case .providers:
            navPath.append(SettingsDestination.providers)
        case .providerDetail(let id):
            navPath.append(SettingsDestination.providers)
            navPath.append(SettingsDestination.providerDetail(instanceId: id))
        case .modelGroups:
            navPath.append(SettingsDestination.modelGroups)
        case .modelGroupDetail(let id):
            navPath.append(SettingsDestination.modelGroups)
            navPath.append(SettingsDestination.modelGroupDetail(groupId: id))
        case .usage:
            navPath.append(SettingsDestination.usage)
        case .skills:
            navPath.append(SettingsDestination.skills)
        case .soul:
            navPath.append(SettingsDestination.soul)
        case .tools:
            navPath.append(SettingsDestination.tools)
        case .memory:
            navPath.append(SettingsDestination.memory)
        case .storage:
            navPath.append(SettingsDestination.storage)
        case .mountedFolders:
            navPath.append(SettingsDestination.mountedFolders)
        case .sharedFolders:
            navPath.append(SettingsDestination.sharedFolders)
        case .logs:
            navPath.append(SettingsDestination.logs)
        case .appearance:
            navPath.append(SettingsDestination.appearance)
        case .background:
            navPath.append(SettingsDestination.background)
        case .about:
            navPath.append(SettingsDestination.about)
        case .permissions:
            navPath.append(SettingsDestination.permissions)
        case .environments:
            navPath.append(SettingsDestination.environments)
        case .network:
            navPath.append(SettingsDestination.network)
        case .tailscale:
            navPath.append(SettingsDestination.tailscale)
        case .proxies:
            navPath.append(SettingsDestination.proxies)
        case .proxyDetail(let id):
            navPath.append(SettingsDestination.proxyDetail(proxyId: id))
        case .containerDns:
            navPath.append(SettingsDestination.containerDns)
        case .mcpIntegrations:
            navPath.append(SettingsDestination.mcpIntegrations)
        case .mcpServerDetail(let id):
            navPath.append(SettingsDestination.mcpServerDetail(serverId: id))
        }
        deepLink.pendingSettingsTarget = nil
    }

    /// Compose the feedback mailto URL with a prefilled body that includes
    /// app version, iOS version, and a machine identifier, plus a prompt
    /// asking the user to attach a screenshot manually (mailto:// can't
    /// auto-attach). Using URLComponents so the subject and body go through
    /// proper URL encoding without hand-rolling addingPercentEncoding calls.
    fileprivate static func makeFeedbackEmailURL() -> URL? {
        let bundle = Bundle.main
        let appVersion = bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = bundle.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        let iosVersion = UIDevice.current.systemVersion
        let device = machineIdentifier()

        let body = """
        Please describe your feedback:


        ---
        App Version: \(appVersion) (\(build))
        iOS Version: \(iosVersion)
        Device: \(device)

        Screenshot (optional): Please attach a screenshot if relevant.
        """

        var components = URLComponents()
        components.scheme = "mailto"
        components.path = "dev@openminis.app"
        components.queryItems = [
            URLQueryItem(name: "subject", value: "Minis Feedback"),
            URLQueryItem(name: "body", value: body),
        ]
        return components.url
    }

    /// Build the GitHub Issue URL with a bilingual bug-report template
    /// pre-filled with platform / OS / app / device info. SwiftUI `Link`
    /// hands the URL to UIApplication.shared.open, which routes to Safari.
    fileprivate static func makeBugReportURL() -> URL? {
        let bundle = Bundle.main
        let appVersion = bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = bundle.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        let iosVersion = UIDevice.current.systemVersion
        let device = machineIdentifier()

        let body = """
        ## 📝 Problem Summary

        <!-- Briefly describe the issue you encountered -->


        ## 📱 Basic Information

        | Field | Value |
        |-------|-------|
        | Platform | iOS |
        | OS Version | iOS \(iosVersion) |
        | Minis Version | \(appVersion) (build \(build)) |
        | Device Model | \(device) |

        ## 🔁 Steps to Reproduce

        1.
        2.
        3.

        ## ❌ Error Details

        ```
        paste error here
        ```

        ## ✅ Expected Behavior



        ## 🗂️ Additional Information

        """

        var components = URLComponents(string: "https://github.com/OpenMinis/OpenMinis/issues/new")
        components?.queryItems = [
            URLQueryItem(name: "template", value: "bug_report.md"),
            URLQueryItem(name: "title", value: "[Bug] "),
            URLQueryItem(name: "body", value: body),
        ]
        return components?.url
    }

    /// Returns the hardware model identifier, e.g. "iPhone16,2".
    /// `UIDevice.current.model` returns the generic "iPhone" / "iPad" and
    /// isn't useful in a bug report, so we fall back to utsname.
    private static func machineIdentifier() -> String {
        var sys = utsname()
        uname(&sys)
        let id = withUnsafePointer(to: &sys.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(_SYS_NAMELEN)) {
                String(cString: $0)
            }
        }
        return id.isEmpty ? UIDevice.current.model : id
    }
}

#Preview {
    ContentView()
}
