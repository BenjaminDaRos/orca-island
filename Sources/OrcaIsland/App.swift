import AppKit
import SwiftUI
import OrcaCore

extension AgentState {
    var color: Color {
        switch self {
        case .needsInput, .needsApproval, .attention: Color(red: 0.94, green: 0.65, blue: 0.24)
        case .completed: Color(red: 0.21, green: 0.79, blue: 0.49)
        case .working: Color(red: 0.33, green: 0.61, blue: 0.96)
        case .error: Color(red: 1, green: 0.36, blue: 0.36)
        default: .gray
        }
    }
    var icon: String {
        switch self {
        case .needsInput, .attention: "bubble.left"
        case .needsApproval: "hand.raised"
        case .completed: "checkmark.circle.fill"
        case .working: "circle.dotted"
        case .error: "exclamationmark.circle.fill"
        default: "circle"
        }
    }
}

struct AgentList: View {
    @ObservedObject var store: Store
    var showNotchToggle = false
    /// nil = everything; a feed = only what was notified for it (opened from its chip in the bar).
    var feed: Feed?
    var openSettings: (() -> Void)?
    @State private var rowFrames: [MiddleClickRow] = []
    private var shownAgents: [Agent] {
        feed == .agents ? store.pendingAgents : store.agents
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "waveform.path").foregroundStyle(.secondary)
                Text("Orca Island").font(.headline)
                Text("\(store.agents.count) · \(store.pending) non lus").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                Button(action: openSettings ?? store.showSettings) { Image(systemName: "gearshape") }
                    .buttonStyle(.plain).accessibilityLabel("Réglages")
            }
            if showNotchToggle {
                Toggle("Afficher Orca Island sur l’écran", isOn: $store.notch)
                    .toggleStyle(.switch)
                ScreenPicker(store: store)
            }
            // Keep the list at the same vertical position whether a command is idle, successful or failed.
            HStack(spacing: 8) {
                Text(store.connection).foregroundStyle(store.demo ? .orange : .secondary)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                if let error = store.error {
                    Text(error).foregroundStyle(.red).help(error)
                } else if let result = store.lastNavigation {
                    Text(result).foregroundStyle(.green).help(result)
                }
            }
            .font(.caption)
            .lineLimit(1)
            .frame(height: 16)
            if let feed, feed != .agents { EmptyView() }
            else if shownAgents.isEmpty {
                Text(feed == nil ? "Aucun agent détecté" : "Rien à traiter côté agents").foregroundStyle(.secondary).padding(.vertical, 20)
            } else {
                ScrollView {
                    if store.groupConversationsByProject {
                        groupedConversations
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(agentOrder(shownAgents, collapsed: store.collapsedProjects, groupedByProject: false)) { agent in
                                AgentRow(store: store, agent: agent, showsProject: true)
                            }
                        }
                    }
                }
                .frame(maxHeight: 400)
                .coordinateSpace(name: AgentScrollSpace.name)
                .onPreferenceChange(AgentRowFrames.self) { rowFrames = $0 }
                .background {
                    MiddleClickViewport(rows: rowFrames, enabled: !store.closeBusy && !store.navigationInProgress) { id in
                        store.requestClose(id: id)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            ForEach(Feed.allCases.filter { $0.inboxKind != nil && (feed == nil || feed == $0) }, id: \.self) { InboxSection(store: store, feed: $0) }
            if let feed, feed != .agents, store.items(feed).isEmpty { Text("Rien à traiter").foregroundStyle(.secondary).padding(.vertical, 20) }
            Divider()
            HStack {
                Button("Actualiser") { Task { await store.refresh() } }.buttonStyle(.plain)
                Spacer()
                Button("Quitter") { NSApp.terminate(nil) }.buttonStyle(.plain)
            }.font(.caption).foregroundStyle(.secondary)
        }
        .padding(20).frame(width: 440)
        .overlay {
            if let agent = store.closeRequest {
                ZStack {
                    Color.black.opacity(0.65)
                    CloseConfirmationView(store: store, agent: agent).id(agent.id)
                        .padding(22)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onDisappear { store.cancelClose() }
    }

    private var groupedConversations: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(ConversationProject.ordered(from: shownAgents)) { group in
                let project = group.id
                let agents = group.agents
                DisclosureGroup(isExpanded: Binding(
                    get: { !store.collapsedProjects.contains(project) },
                    set: { expanded in
                        if expanded { store.collapsedProjects.remove(project) }
                        else { store.collapsedProjects.insert(project) }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(agents) { agent in
                            AgentRow(store: store, agent: agent)
                        }
                    }.padding(.top, 8)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "folder.fill").foregroundStyle(.secondary)
                        Text(project).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text("\(agents.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        Spacer()
                        let needsYou = agents.filter { $0.state.needsPerson }.count
                        if needsYou > 0 {
                            Label("\(needsYou)", systemImage: "exclamationmark.bubble.fill")
                                .foregroundStyle(AgentState.attention.color)
                                .accessibilityLabel("\(needsYou) nécessitent une intervention")
                        }
                        let unread = agents.filter { store.isUnread($0) }.count
                        if unread > 0 {
                            Label("\(unread)", systemImage: "circle.fill")
                                .foregroundStyle(.orange)
                                .accessibilityLabel("\(unread) non lus")
                        }
                    }.font(.caption.monospacedDigit())
                }
            }
        }
    }
}

private struct CloseConfirmationView: View {
    @ObservedObject var store: Store
    let agent: Agent
    @State private var suppress = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Fermer cette conversation ?", systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
                .foregroundStyle(.orange)
            Text(agent.title).font(.subheadline.weight(.semibold)).lineLimit(3)
            Text(agent.project + " · " + agent.workspace).font(.caption).foregroundStyle(.secondary)
            Text(store.demo ? "Cette fermeture est simulée." : "L’agent peut être interrompu si une tâche est en cours.")
                .font(.caption).foregroundStyle(.secondary)
            Toggle("Ne plus demander de confirmation", isOn: $suppress).toggleStyle(.checkbox)
                .font(.caption)
            HStack {
                Spacer()
                Button("Non") { store.cancelClose() }.keyboardShortcut(.cancelAction)
                Button("Oui", role: .destructive) { store.confirmClose(suppress: suppress) }
            }
        }
        .padding(18)
        .frame(maxWidth: 340)
        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.15)) }
        .shadow(radius: 14)
    }
}

/// Opening and closing are separate buttons; a middle click anywhere on the row requests the same close.
private struct AgentRow: View {
    @ObservedObject var store: Store
    let agent: Agent
    var showsProject = false
    var body: some View {
        let state = agent.state
        let unread = store.isUnread(agent)
        HStack(alignment: showsProject ? .top : .center, spacing: 8) {
            Button { Task { await store.navigate(agent) } } label: {
                VStack(alignment: .leading, spacing: 4) {
                    if showsProject { projectHeader }
                    HStack(spacing: 10) {
                        Image(systemName: state.icon).foregroundStyle(state.color).frame(width: 22)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(agent.title).font(.subheadline.weight(.medium)).lineLimit(1)
                                .foregroundStyle(unread ? Color.orange : Color.primary)
                            if !showsProject { workspaceLabel }
                            Text(state.rawValue).font(.caption2.weight(.semibold)).foregroundStyle(state.color)
                            if let detail = agent.detail {
                                Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }
                        Spacer(minLength: 8)
                        if unread { Circle().fill(.orange).frame(width: 6, height: 6).accessibilityLabel("Non lue") }
                        Text(agent.lastActivity, style: .relative).font(.caption2).foregroundStyle(.secondary)
                        Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(store.navigationInProgress || store.closingAgentID == agent.id || store.closeRequest != nil).accessibilityHint("Ouvrir cette conversation dans Orca")
            Button { store.requestClose(agent) } label: {
                Image(systemName: store.closingAgentID == agent.id ? "hourglass" : "xmark")
                    .font(.caption.weight(.semibold))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .disabled(store.closeBusy || store.navigationInProgress || !store.canClose(agent))
            .accessibilityLabel("Fermer cette conversation : \(agent.title)")
            .help(store.canClose(agent) ? "Fermer la conversation (clic molette)" : agent.hasLivePty == false ? "Orca ne signale aucun terminal actif pour cette conversation" : "Fermeture non disponible pour cette conversation")
        }
        .padding(8)
        .background(unread ? Color.orange.opacity(0.13) : Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            if store.isSelected(agent) {
                RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.7), lineWidth: 1.5).allowsHitTesting(false)
            }
        }
        .background {
            if store.canClose(agent) {
                GeometryReader { geometry in
                    Color.clear.preference(key: AgentRowFrames.self, value: [
                        MiddleClickRow(agentID: agent.id, frame: geometry.frame(in: .named(AgentScrollSpace.name)))
                    ])
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }

    private var projectHeader: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(agent.project)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color(red: 0.43, green: 0.73, blue: 1))
                .lineLimit(1)
                .help(agent.project)
            Spacer(minLength: 0)
            workspaceLabel.truncationMode(.middle)
        }
        .frame(minHeight: 24)
    }

    private var workspaceLabel: some View {
        Text(agent.workspace).font(.caption).foregroundStyle(.secondary).lineLimit(1).help(agent.workspace)
    }
}

/// Entries of one inbox feed (Slack drafts, PR reviews): a click opens it, the cross marks it handled.
struct InboxSection: View {
    @ObservedObject var store: Store
    let feed: Feed
    var body: some View {
        let items = store.items(feed)
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(feed.rawValue.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(AgentState.attention.color)
                ForEach(items) { item in
                    HStack(spacing: 10) {
                        Button { store.open(item) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                if feed != .slack { Text(item.title).font(.caption.weight(.semibold)).foregroundStyle(.secondary) }
                                Text(item.message).font(.subheadline.weight(.medium)).lineLimit(2)
                                Text(item.at).font(.caption2).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }.buttonStyle(.plain)
                        Button { store.dismiss(item) } label: { Image(systemName: "xmark") }
                            .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Marquer comme traité")
                    }.padding(8).background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
                        .overlay { if store.isSelected(item, in: feed) { RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.7), lineWidth: 1.5) } }
                }
            }
        }
    }
}

struct ScreenPicker: View {
    @ObservedObject var store: Store
    var body: some View {
        Picker("Écran", selection: $store.screenName) {
            Text("Automatique (encoche)").tag("")
            ForEach(NSScreen.screens.map(\.localizedName), id: \.self) { Text($0).tag($0) }
        }
    }
}

struct SettingsView: View {
    @ObservedObject var store: Store
    var body: some View {
        Form {
            Section("Intégration") {
                let info = Bundle.main.infoDictionary
                let test = (info?["OrcaRef"] as? String ?? "main") != "main"
                Text((test ? "Version de test : " : "Version de production : ") + (info?["OrcaBuild"] as? String ?? "inconnue"))
                    .foregroundStyle(test ? Color.orange : Color.secondary)
                Text(store.connection)
                Toggle("Afficher Orca Island sur l’écran", isOn: $store.notch)
                ScreenPicker(store: store)
                Slider(value: $store.barScale, in: 0.7...1.6, step: 0.1) { Text("Taille de la barre") }
                DisclosureGroup("Réglage fin") {
                    Slider(value: $store.barWidth, in: 0.6...2, step: 0.05) { Text("Largeur") }
                    Slider(value: $store.barHeight, in: 0.6...2, step: 0.05) { Text("Hauteur") }
                    Button("Réinitialiser") { store.barWidth = 1; store.barHeight = 1 }.disabled(store.barWidth == 1 && store.barHeight == 1)
                }
                Toggle("Mode démonstration (agents fictifs)", isOn: Binding(get: { store.demo }, set: { store.setDemo($0) }))
                Button("Actualiser") { Task { await store.refresh() } }
                Toggle("Confirmer la fermeture des conversations", isOn: $store.confirmConversationClose)
            }
            Section("Conversations") {
                Toggle("Regrouper les conversations par projet", isOn: $store.groupConversationsByProject)
            }
            Section("Projets affichés") {
                ForEach(store.knownProjects, id: \.self) { project in
                    Toggle(project, isOn: Binding(
                        get: { !store.hiddenProjects.contains(project) },
                        set: { if $0 { store.hiddenProjects.remove(project) } else { store.hiddenProjects.insert(project) } }))
                }
            }
            Section("Notifications") {
                Toggle("Notifications système", isOn: $store.notifications)
                Toggle("Fin de tâche", isOn: $store.notifyCompleted)
                Toggle("Attente de réponse", isOn: $store.notifyInput)
                Toggle("Demande de validation", isOn: $store.notifyApproval)
                Toggle("Erreur", isOn: $store.notifyError)
                Toggle("Mode silencieux", isOn: $store.silent)
                Text("Raccourci clavier : ⌘⇧O ouvre Orca Island ; ←/→ change de type, ↑/↓ choisit, ⏎ ouvre, ⌫ marque comme traité, ⎋ replie.").font(.caption).foregroundStyle(.secondary)
                Button("Autoriser les notifications macOS") { store.requestNotifications() }
            }
        }.formStyle(.grouped).frame(width: 460, height: 560)
    }
}

@main struct OrcaIslandApp: App {
    @StateObject private var store = Store.shared
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene {
        MenuBarExtra {
            AgentList(store: store, showNotchToggle: true)
        } label: {
            Label("\(store.working) · \(store.attention) · \(store.pending)", systemImage: store.attention > 0 || store.pending > 0 ? "exclamationmark.bubble.fill" : "waveform.path")

        }.menuBarExtraStyle(.window)
        Settings { SettingsView(store: store) }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private var island: IslandPanel?
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        Store.shared.start()
        if CommandLine.arguments.contains("--demo") { Store.shared.setDemo(true) }
        island = IslandPanel(store: Store.shared)
    }
}

@MainActor final class SettingsWindow {
    static let shared = SettingsWindow()
    private var window: NSWindow?
    func show(store: Store) {
        let settingsWindow: NSWindow
        if let window {
            settingsWindow = window
        } else {
            let controller = NSHostingController(rootView: SettingsView(store: store))
            settingsWindow = NSWindow(contentViewController: controller)
            settingsWindow.title = "Réglages Orca Island"
            settingsWindow.styleMask = [.titled, .closable]
            settingsWindow.isReleasedWhenClosed = false
            window = settingsWindow
        }
        // The first screen is the primary display even when another screen has keyboard focus.
        if let visibleFrame = NSScreen.screens.first?.visibleFrame {
            let size = settingsWindow.frame.size
            settingsWindow.setFrameOrigin(NSPoint(x: visibleFrame.midX - size.width / 2,
                                                  y: visibleFrame.midY - size.height / 2))
        }
        NSApp.activate()
        settingsWindow.makeKeyAndOrderFront(nil)
    }
}
