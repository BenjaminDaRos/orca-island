import Foundation
import CoreGraphics
import OrcaCore

@main struct CoreTests {
    static func main() throws {
        try CoreTests().testEvidence()
        try CoreTests().testNavigation()
        CoreTests().testIslandGeometry()
        try CoreTests().testConversationOrder()
        if CommandLine.arguments.contains("--inventory") {
            let data = FileHandle.standardInput.readDataToEndOfFile()
            guard let inventory = try JSONDecoder().decode(Envelope<Inventory>.self, from: data).result else { fatalError("No inventory") }
            precondition(!inventory.truncated)
            print("Live local Codex agents decoded: \(inventory.agents.count)")
        }
        print("Core checks passed")
    }
    func row(_ state: String, extra: String = "") throws -> Row {
        try JSONDecoder().decode(Row.self, from: Data("""
        {"paneKey":"tab:leaf","state":"\(state)","stateStartedAt":1000\(extra)}
        """.utf8))
    }
    func testEvidence() throws {
        checkEqual(try row("working").classification, .working)
        checkEqual(try row("done").classification, .unknown)
        checkEqual(try row("done", extra: ",\"mainAgent\":{\"outcome\":\"success\"}").classification, .completed)
        checkEqual(try row("done", extra: ",\"mainAgent\":{\"outcome\":\"failure\"}").classification, .error)
        checkEqual(try row("waiting").classification, .attention)
        checkEqual(try row("waiting", extra: ",\"programStatus\":{\"state\":\"blocked\",\"kind\":\"permission\"}").classification, .needsApproval)
        checkEqual(try row("blocked", extra: ",\"programStatus\":{\"state\":\"blocked\",\"kind\":\"question\"}").classification, .needsInput)
        checkEqual(try row("working", extra: ",\"activity\":{\"status\":\"unverifiable\"}").classification, .unknown)
    }
    func testConversationOrder() throws {
        func agent(_ id: String, _ project: String, _ state: AgentState, _ timestamp: Double) -> Agent {
            Agent(session: id, pane: "pane", workspaceID: project, title: id,
                  project: project, workspace: "main", state: state,
                  since: Date(timeIntervalSince1970: timestamp))
        }
        let old = agent("old", "Z", .needsApproval, 100)
        let recent = agent("recent", "Z", .working, 300)
        let other = agent("other", "A", .completed, 400)
        let middle = agent("middle", "Z", .idle, 200)
        let initial = [old, recent, other, middle]
        let groups = ConversationProject.ordered(from: initial)
        checkEqual(groups.map(\.id), ["A", "Z"])
        checkEqual(groups[1].agents, [recent, middle, old])
        // A waiting or finished conversation brings its project to the top on refresh.
        for state in [AgentState.needsInput, .needsApproval, .completed] {
            let updated = agent("old", "Z", state, 500)
            let reordered = ConversationProject.ordered(from: [other, middle, recent, updated])
            checkEqual(reordered.map(\.id), ["Z", "A"])
            checkEqual(reordered[0].agents, [updated, recent, middle])
        }
        // A poll in a different input order does not shuffle tied rows or projects.
        let tieA = agent("a", "Z", .completed, 400)
        let tieB = agent("b", "Z", .working, 400)
        let tied = [tieB, other, tieA]
        let ordered = ConversationProject.ordered(from: tied)
        checkEqual(ordered.map(\.id), ["A", "Z"])
        checkEqual(ordered[1].agents, [tieA, tieB])
        checkEqual(ConversationProject.ordered(from: Array(tied.reversed())), ordered)
        checkEqual(ConversationProject.ordered(from: []), [])
        // Orca can update a running conversation without changing its stateStartedAt.
        let inventory = try JSONDecoder().decode(Inventory.self, from: Data("""
        {"truncated":false,"worktrees":[
            {"worktreeId":"z","displayName":"main","repo":"Z","hostId":"local","agents":[
                {"paneKey":"running","state":"working","stateStartedAt":100000,"updatedAt":600000}
            ]},
            {"worktreeId":"a","displayName":"main","repo":"A","hostId":"local","agents":[
                {"paneKey":"done","state":"done","stateStartedAt":400000}
            ]}
        ]}
        """.utf8))
        let active = inventory.agents[0]
        checkEqual(active.since, Date(timeIntervalSince1970: 100))
        checkEqual(active.lastActivity, Date(timeIntervalSince1970: 600))
        checkEqual(inventory.agents[1].lastActivity, inventory.agents[1].since)
        checkEqual(ConversationProject.ordered(from: inventory.agents).map(\.id), ["Z", "A"])

    }
    func testIslandGeometry() {
        let external = CGRect(x: 0, y: 0, width: 3440, height: 1440)
        let visible = CGRect(x: 0, y: 0, width: 3440, height: 1415)
        let floating = IslandGeometry(screen: external, visible: visible, notch: nil, expanded: false)
        checkEqual(floating.frame.midX, 1720)
        checkEqual(floating.frame.maxY, external.maxY)
        checkEqual(floating.frame.height, 32)
        let expanded = IslandGeometry(screen: external, visible: visible, notch: nil, expanded: true)
        checkEqual(expanded.frame.maxY, external.maxY)
        let laptop = CGRect(x: -1470, y: -739, width: 1470, height: 956)
        let notch = CGRect(x: -824, y: 185, width: 179, height: 32)
        let attached = IslandGeometry(screen: laptop, visible: laptop, notch: notch, expanded: false)
        checkEqual(attached.frame.midX, notch.midX)
        checkEqual(attached.frame.maxY, laptop.maxY)
        checkEqual(attached.frame.width, 351)
        let large = IslandGeometry(screen: laptop, visible: laptop, notch: notch, expanded: false, scale: 1.5)
        checkEqual(large.frame.width, 179 + 2 * 129)
        checkEqual(large.chipWidth, 90)
        let wide = IslandGeometry(screen: laptop, visible: laptop, notch: notch, expanded: false, chips: 3, widthFactor: 1.5)
        checkEqual(wide.chipWidth, 90)
        checkEqual(wide.frame.width, 179 + 2 * (3 * 90 + 4))
        let tall = IslandGeometry(screen: external, visible: visible, notch: nil, expanded: false, heightFactor: 1.5)
        checkEqual(tall.frame.height, 48)
        let thin = IslandGeometry(screen: laptop, visible: laptop, notch: notch, expanded: false, heightFactor: 0.5)
        checkEqual(thin.frame.height, 32)
    }
    func testNavigation() throws {
        let agent = Agent(session: "session", pane: "tab:leaf", workspaceID: "workspace", title: "A", project: "P", workspace: "W", state: .working, since: Date())
        let places = try JSONDecoder().decode(Places.self, from: Data("""
        {"places":[{"orcaSessionId":"session","paneKey":"tab:leaf","worktreeId":"workspace","kind":"terminal","hostId":"local"}]}
        """.utf8))
        let terms = try JSONDecoder().decode(Terminals.self, from: Data("""
        {"truncated":false,"terminals":[{"handle":"wrong","tabId":"tab","leafId":"other","worktreeId":"workspace","connected":true,"executionHostId":"local"},{"handle":"right","tabId":"tab","leafId":"leaf","worktreeId":"workspace","connected":true,"executionHostId":"local"}]}
        """.utf8))
        guard let terminal = Navigation.terminal(for: agent, places: places, terminals: terms) else { fatalError("No terminal") }
        checkEqual(terminal.handle, "right")
        let focus = try JSONDecoder().decode(Focus.self, from: Data("""
        {"handle":"right","tabId":"tab","worktreeId":"workspace","navigated":false}
        """.utf8))
        precondition(!Navigation.confirms(focus, terminal: terminal))
        // An orphaned terminal keeps the pane key in `recordedPaneKey` but has pty ids as tab/leaf: no exact match.
        let orphan = try JSONDecoder().decode(Terminals.self, from: Data("""
        {"truncated":false,"terminals":[{"handle":"o","tabId":"pty:x","leafId":"pty:x","worktreeId":"workspace","connected":true,"executionHostId":"local"}]}
        """.utf8))
        precondition(Navigation.terminal(for: agent, places: places, terminals: orphan) == nil)
        checkEqual(Navigation.worktreeSelector(for: agent), "id:workspace")
        let folder = Agent(session: "s", pane: "t:l", workspaceID: "folder:abc", title: "A", project: "P", workspace: "W", state: .working, since: Date())
        checkEqual(Navigation.worktreeSelector(for: folder), "folder:abc")
    }
}

func checkEqual<T: Equatable>(_ a: T, _ b: T) { precondition(a == b, "\(a) != \(b)") }
