import AppKit
import SwiftUI
import UserNotifications
import OrcaCore

@MainActor final class Store: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = Store()
    @Published var agents: [Agent] = []
    @Published var inbox: [InboxItem] = []
    @Published var unread: [String: String] = [:]
    @Published var connection = "Connexion…"
    @Published var error: String?
    @Published var lastNavigation: String?
    @Published var demo = false
    @Published var navigationInProgress = false
    @Published private(set) var closeRequest: Agent?
    @Published private(set) var closingAgentID: String?
    var closeBusy: Bool { closeRequest != nil || closingAgentID != nil }
    @Published var confirmConversationClose = UserDefaults.standard.object(forKey: "confirmConversationClose") as? Bool ?? true {
        didSet { if !demo { UserDefaults.standard.set(confirmConversationClose, forKey: "confirmConversationClose") } }
    }
    @Published var groupConversationsByProject = UserDefaults.standard.object(forKey: "groupConversationsByProject") as? Bool ?? true {
        didSet { UserDefaults.standard.set(groupConversationsByProject, forKey: "groupConversationsByProject") }
    }
    @Published var collapsedProjects = Set(UserDefaults.standard.stringArray(forKey: "collapsedProjects") ?? []) {
        didSet { UserDefaults.standard.set(collapsedProjects.sorted(), forKey: "collapsedProjects") }
    }
    /// Projects the user turned off; empty (the default) means every project shows.
    @Published var hiddenProjects = Set(UserDefaults.standard.stringArray(forKey: "hiddenProjects") ?? []) {
        didSet {
            UserDefaults.standard.set(hiddenProjects.sorted(), forKey: "hiddenProjects")
            agents = visibleAgents(fetched, hiding: hiddenProjects)
        }
    }
    /// Every project Orca reports (plus hidden ones, so they can be turned back on), for the settings list.
    var knownProjects: [String] { Set(fetched.map(\.project)).union(hiddenProjects).sorted() }
    private var fetched: [Agent] = []
    @AppStorage("silent") var silent = false
    @Published var notch = UserDefaults.standard.object(forKey: "notch") as? Bool ?? true {
        didSet { UserDefaults.standard.set(notch, forKey: "notch") }
    }
    /// Size of the compact bar: 1 is the default, the settings slider goes from 0.7 to 1.6.
    @Published var barScale = UserDefaults.standard.object(forKey: "barScale") as? Double ?? 1 {
        didSet { UserDefaults.standard.set(barScale, forKey: "barScale") }
    }
    /// Fine adjustment on top of `barScale`, width and height apart; 1 = no change.
    @Published var barWidth = UserDefaults.standard.object(forKey: "barWidth") as? Double ?? 1 {
        didSet { UserDefaults.standard.set(barWidth, forKey: "barWidth") }
    }
    @Published var barHeight = UserDefaults.standard.object(forKey: "barHeight") as? Double ?? 1 {
        didSet { UserDefaults.standard.set(barHeight, forKey: "barHeight") }
    }
    /// Name of the screen the island sits on; empty = automatic (the one with a notch).
    @Published var screenName = UserDefaults.standard.string(forKey: "screenName") ?? "" {
        didSet { UserDefaults.standard.set(screenName, forKey: "screenName") }
    }
    @AppStorage("notifications") var notifications = true
    @AppStorage("notifyCompleted") var notifyCompleted = true
    @AppStorage("notifyInput") var notifyInput = true
    @AppStorage("notifyApproval") var notifyApproval = true
    @AppStorage("notifyError") var notifyError = true
    private var initialized = false
    private var lastEvents: [String: String] = [:]
    private var refreshing = false
    private var generation = 0
    private var loop: Task<Void, Never>?

    var attention: Int { agents.filter { $0.state.needsPerson }.count }
    var pending: Int { UnreadEvents.count(in: agents, unread: unread) }
    func isUnread(_ agent: Agent) -> Bool { UnreadEvents.contains(agent, in: unread) }
    var working: Int { agents.filter { $0.state == .working }.count }

    @Published var keyboard = Keyboard(feed: .agents)
    @Published var keyboardActive = false
    var pendingAgents: [Agent] { agents.filter { $0.isNotified(unread: isUnread($0)) } }

    /// Agents notified, in the order the list shows them: what the arrow keys walk through in the agents feed.
    var notifiedAgents: [Agent] {
        agentOrder(pendingAgents, collapsed: collapsedProjects, groupedByProject: groupConversationsByProject)
    }
    var keyCounts: [Feed: Int] { [.agents: notifiedAgents.count, .slack: items(.slack).count, .github: items(.github).count] }
    private func selectedRow(_ feed: Feed, count: Int) -> Int? {
        keyboardActive && keyboard.feed == feed && count > 0 ? max(0, min(keyboard.index, count - 1)) : nil
    }
    func isSelected(_ agent: Agent) -> Bool {
        selectedRow(.agents, count: notifiedAgents.count).map { notifiedAgents[$0].id == agent.id } ?? false
    }
    func isSelected(_ item: InboxItem, in feed: Feed) -> Bool {
        let list = items(feed)
        return selectedRow(feed, count: list.count).map { list[$0].id == item.id } ?? false
    }
    func perform(_ action: Keyboard.Action) {
        switch action {
        case .open(.agents, let i):
            guard notifiedAgents.indices.contains(i) else { return }
            let agent = notifiedAgents[i]
            Task { await navigate(agent) }
        case .open(let feed, let i): open(items(feed)[i])
        case .dismiss(let feed, let i): dismiss(items(feed)[i])
        case .none, .collapse: break
        }
    }

    func items(_ feed: Feed) -> [InboxItem] { inbox.filter { $0.kind == feed.inboxKind } }

    func open(_ item: InboxItem) {
        if item.kind == "slack", let url = item.slackURL { openInSlack(url); return }
        switch item.target {
        case .url(let url): NSWorkspace.shared.open(url)
        case .worktree(let path):
            Task {
                _ = try? await CLI.call(["worktree", "activate", "--worktree", "path:" + path], as: Ignored.self)
                if let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.stablyai.orca").first { app.unhide(); app.activate() }
            }
        case nil: break
        }
    }

    /// Hands the link to the Slack app so it lands on the conversation; the browser only when Slack is not installed.
    private func openInSlack(_ url: URL) {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.tinyspeck.slackmacgap") else { NSWorkspace.shared.open(url); return }
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }

    func dismiss(_ item: InboxItem) {
        try? Inbox.dismiss(item.id)
        inbox = Inbox.read()
    }

    func start() {
        guard loop == nil else { return }
        UNUserNotificationCenter.current().delegate = self
        unread = UserDefaults.standard.dictionary(forKey: "unread") as? [String: String] ?? [:]
        lastEvents = UserDefaults.standard.dictionary(forKey: "lastEvents") as? [String: String] ?? [:]
        loop = Task {
            while !Task.isCancelled {
                if !demo {
                    let nextInbox = Inbox.read()
                    if inbox != nextInbox { inbox = nextInbox }
                }
                await refresh()
                try? await Task.sleep(for: .seconds(connection == "Orca connecté" ? 5 : 15))
            }
        }
    }

    func refresh() async {
        guard !demo, !refreshing, closingAgentID == nil else { return }
        refreshing = true
        defer { refreshing = false }
        let version = generation
        do {
            let inventory = try await CLI.call(["worktree", "ps", "--agent-wait"], as: Inventory.self)
            guard version == generation, NSEvent.pressedMouseButtons & 0b101 == 0 else { return }
            guard !inventory.truncated else { throw OrcaError.incomplete }
            accept(inventory.agents)
            if connection != "Orca connecté" { connection = "Orca connecté" }
        } catch {
            guard version == generation, NSEvent.pressedMouseButtons & 0b101 == 0 else { return }
            if connection != error.localizedDescription { connection = error.localizedDescription }
            let unknown = agents.map { var agent = $0; agent.state = .unknown; return agent }
            if agents != unknown { agents = unknown }
        }
    }

    private func accept(_ next: [Agent]) {
        let old = lastEvents
        fetched = next
        let next = visibleAgents(next, hiding: hiddenProjects)
        let previousUnread = unread
        let nextUnread = UnreadEvents.updated(unread, previous: old, agents: fetched, initialized: initialized)
        if unread != nextUnread { unread = nextUnread }
        if !demo { removeNotifications(UnreadEvents.cleared(previousUnread, current: nextUnread)) }
        for agent in next where isUnread(agent) && !UnreadEvents.contains(agent, in: previousUnread) {
            if !demo && notifications && initialized && notificationEnabled(agent.state) { notify(agent) }
        }
        if agents != next { agents = next }
        lastEvents = Dictionary(fetched.map { ($0.id, $0.eventID) }, uniquingKeysWith: { first, _ in first })
        initialized = true
        if old != lastEvents || previousUnread != unread { persist() }
    }

    private func persist() {
        guard !demo else { return }
        UserDefaults.standard.set(unread, forKey: "unread")
        UserDefaults.standard.set(lastEvents, forKey: "lastEvents")
    }

    func setDemo(_ value: Bool) {
        guard !navigationInProgress, !closeBusy else { return }
        generation += 1
        error = nil
        lastNavigation = nil
        demo = value
        initialized = false
        unread = [:]
        agents = []
        lastEvents = [:]
        if value {
            inbox = []
            connection = "MODE DÉMONSTRATION"
            initialized = true
            accept(AgentState.allCases.enumerated().map { index, state in
                Agent(session: "demo-\(index)", pane: "demo", workspaceID: "demo", title:
                      ["Choisir le périmètre de recherche", "Autoriser la compilation", "Confirmer une décision",
                       "Tests de synchronisation", "Corriger la compilation", "Refactorisation du module",
                       "Préparer la prochaine tâche", "Session déconnectée"][index],
                      project: "Projet fictif", workspace: "main", state: state,
                      since: Date().addingTimeInterval(Double(-index * 45)))
            })
        } else {
            connection = "Connexion…"
            confirmConversationClose = UserDefaults.standard.object(forKey: "confirmConversationClose") as? Bool ?? true
            unread = UserDefaults.standard.dictionary(forKey: "unread") as? [String: String] ?? [:]
            lastEvents = UserDefaults.standard.dictionary(forKey: "lastEvents") as? [String: String] ?? [:]
        }
    }

    func showSettings() {
        SettingsWindow.shared.show(store: self)
    }

    func requestNotifications() {
        Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) }
    }
    private func notificationEnabled(_ state: AgentState) -> Bool {
        switch state {
        case .completed: notifyCompleted
        case .needsInput, .attention: notifyInput
        case .needsApproval: notifyApproval
        case .error: notifyError
        default: false
        }
    }
    private func notify(_ agent: Agent) {
        let content = UNMutableNotificationContent()
        content.title = agent.state.rawValue
        content.body = agent.title + " · " + agent.project
        content.userInfo = ["agent": agent.id, "event": agent.eventID]
        if !silent { content.sound = .default }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: agent.eventID, content: content, trigger: nil))
    }

    private func removeNotifications(_ eventIDs: [String]) {
        guard !eventIDs.isEmpty else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: eventIDs)
        center.removeDeliveredNotifications(withIdentifiers: eventIDs)
    }

    func canClose(_ agent: Agent) -> Bool {
        demo || ConversationClosure.isSupported(agent)
    }

    func requestClose(id: String) {
        guard let agent = uniqueCloseTarget(id) else { return }
        requestClose(agent)
    }

    /// Capture the clicked identity synchronously; never resolve an array index after a refresh.
    func requestClose(_ agent: Agent) {
        guard !closeBusy, !navigationInProgress, canClose(agent) else { return }
        guard let current = uniqueCloseTarget(agent.id) else {
            error = "Conversation déplacée ou indisponible — fermeture annulée."
            return
        }
        error = nil
        lastNavigation = nil
        if confirmConversationClose {
            closeRequest = agent
        } else {
            startClose(current)
        }
    }

    func cancelClose() { closeRequest = nil }

    func confirmClose(suppress: Bool) {
        guard let agent = closeRequest else { return }
        closeRequest = nil
        guard let current = uniqueCloseTarget(agent.id) else {
            error = "Conversation déplacée ou indisponible — fermeture annulée."
            return
        }
        if ConversationClosure.shouldRemember(confirmed: true, suppress: suppress) {
            confirmConversationClose = false
        }
        startClose(current)
    }

    private func uniqueCloseTarget(_ id: String) -> Agent? {
        let matches = agents.filter { $0.id == id }
        guard matches.count == 1, let target = matches.first, canClose(target) else { return nil }
        return target
    }

    private func startClose(_ agent: Agent) {
        guard closingAgentID == nil else { return }
        closingAgentID = agent.id
        // Invalidate a poll started before the operation. Only the actual close suspends polling.
        generation += 1
        Task { await close(agent) }
    }

    private func close(_ agent: Agent) async {
        defer { closingAgentID = nil }
        if demo {
            accept(fetched.filter { $0.id != agent.id })
            lastNavigation = "Fermeture simulée : " + agent.title
            return
        }
        do {
            guard let session = agent.session else { throw OrcaError.navigation }
            let selector = Navigation.worktreeSelector(for: agent)
            let terminals = try await CLI.call(["terminal", "list", "--worktree", selector], as: Terminals.self)
            let places = try await CLI.call(["agent", "show", "orca_session_id:" + session], as: Places.self)
            guard let terminal = ConversationClosure.terminal(for: agent, places: places, terminals: terminals),
                  let handle = terminal.handle else { throw OrcaError.navigation }
            let result = try await CLI.call(["terminal", "close", "--terminal", handle], as: TerminalCloseResult.self)
            guard ConversationClosure.confirms(result.close, terminal: terminal) else { throw OrcaError.failed }
            let current = try await CLI.call(["terminal", "list", "--worktree", selector], as: Terminals.self)
            guard ConversationClosure.isGone(terminal, from: current) else { throw OrcaError.failed }
            let eventIDs = fetched.filter { $0.id == agent.id }.map(\.eventID) + [agent.eventID]
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: eventIDs)
            accept(fetched.filter { $0.id != agent.id })
            lastNavigation = "Fermeture confirmée : " + agent.title
        } catch {
            self.error = error.localizedDescription + " — fermeture de « " + agent.title + " » non confirmée."
        }
    }

    func navigate(_ agent: Agent, event: String? = nil) async {
        guard !navigationInProgress, closeRequest == nil, closingAgentID != agent.id else { return }
        error = nil
        lastNavigation = nil
        navigationInProgress = true
        defer { navigationInProgress = false }
        let targetEvent = event ?? agent.eventID
        // When Orca reports read status, wait for its next inventory instead of clearing optimistically.
        // Otherwise acknowledge only the displayed event, not a newer event from a poll.
        if let current = fetched.first(where: { $0.id == agent.id }),
           UnreadEvents.acknowledge(&unread, agent: current, eventID: targetEvent), !demo {
            removeNotifications([targetEvent])
            persist()
        }
        if demo {
            lastNavigation = "Simulation uniquement"
            return
        }
        do {
            guard let session = agent.session, !agent.isChat else { return try await openWorktree(of: agent) }
            let places = try await CLI.call(["agent", "show", "orca_session_id:" + session], as: Places.self)
            let terminals = try await CLI.call(["terminal", "list", "--worktree", agent.workspaceID.hasPrefix("folder:") ? agent.workspaceID : "id:" + agent.workspaceID], as: Terminals.self)
            // Orphaned terminal, closed pane, native chat: no exact conversation to reach, the worktree is the honest fallback.
            guard let terminal = Navigation.terminal(for: agent, places: places, terminals: terminals),
                  let handle = terminal.handle else { return try await openWorktree(of: agent) }
            guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.stablyai.orca").first(where: { $0.bundleURL?.path == "/Applications/Orca.app" }) else { throw OrcaError.navigation }
            let focus = try await CLI.call(["terminal", "switch", "--terminal", handle], as: FocusResult.self)
            guard Navigation.confirms(focus.focus, terminal: terminal) else { throw OrcaError.navigation }
            let confirmedPlaces = try await CLI.call(["agent", "show", "orca_session_id:" + session], as: Places.self)
            guard Navigation.contains(agent, in: confirmedPlaces) else { throw OrcaError.navigation }
            app.unhide()
            guard app.activate() || app.isActive else { throw OrcaError.navigation }
            // Activation is asynchronous; acceptance of the request is not evidence of foreground.
            for _ in 0..<10 where !app.isActive { try? await Task.sleep(for: .milliseconds(100)) }
            guard app.isActive else { throw OrcaError.navigation }
            lastNavigation = "Navigation confirmée : " + agent.title
            error = nil
        } catch { self.error = error.localizedDescription + " — ouverture de la conversation non confirmée." }
    }

    /// Opens the agent's worktree in Orca. Reports the fallback honestly: the conversation itself was not reached.
    private func openWorktree(of agent: Agent) async throws {
        _ = try await CLI.call(["worktree", "activate", "--worktree", Navigation.worktreeSelector(for: agent)], as: Ignored.self)
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.stablyai.orca").first(where: { $0.bundleURL?.path == "/Applications/Orca.app" }) {
            app.unhide()
            app.activate()
        }
        lastNavigation = "Worktree ouvert, conversation exacte introuvable : " + agent.title
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let id = response.notification.request.content.userInfo["agent"] as? String
        let event = response.notification.request.content.userInfo["event"] as? String
        await openNotification(id: id, event: event)
    }
    private func openNotification(id: String?, event: String?) async {
        if !demo && agents.isEmpty {
            if refreshing {
                for _ in 0..<20 where refreshing { try? await Task.sleep(for: .milliseconds(100)) }
            } else { await refresh() }
        }
        guard !demo, let agent = agents.first(where: { $0.id == id }) else {
            error = "Session indisponible ; notification non consultée."
            return
        }
        await navigate(agent, event: event)
    }
}
