import Foundation
import CoreGraphics
import OrcaCore

@main struct CoreTests {
    static func main() throws {
        try CoreTests().testEvidence()
        try CoreTests().testConversationDetails()
        try CoreTests().testNavigation()
        try CoreTests().testConversationClosure()
        CoreTests().testMiddleClick()
        CoreTests().testIslandGeometry()
        try CoreTests().testUnreadEvents()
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
        checkEqual(try row("done", extra: ",\"activity\":{\"status\":\"done\",\"unread\":true}").classification, .completed)
        checkEqual(try row("done", extra: ",\"activity\":{\"status\":\"done\",\"unread\":false},\"programStatus\":{\"state\":\"idle\"}").classification, .completed)
        checkEqual(try row("done", extra: ",\"programStatus\":{\"state\":\"done\"}").classification, .completed)
        checkEqual(try row("done", extra: ",\"activity\":{\"status\":\"done\"},\"mainAgent\":{\"outcome\":\"failure\"}").classification, .error)

        checkEqual(try row("done", extra: ",\"mainAgent\":{\"outcome\":\"success\"}").classification, .completed)
        checkEqual(try row("done", extra: ",\"mainAgent\":{\"outcome\":\"failure\"}").classification, .error)
        checkEqual(try row("waiting").classification, .attention)
        checkEqual(try row("waiting", extra: ",\"programStatus\":{\"state\":\"blocked\",\"kind\":\"permission\"}").classification, .needsApproval)
        checkEqual(try row("blocked", extra: ",\"programStatus\":{\"state\":\"blocked\",\"kind\":\"question\"}").classification, .needsInput)
        checkEqual(try row("working", extra: ",\"activity\":{\"status\":\"unverifiable\"}").classification, .unknown)
    }
    func testConversationDetails() throws {
        let inventory = try JSONDecoder().decode(Inventory.self, from: Data("""
        {"truncated":false,"worktrees":[
            {"worktreeId":"w","displayName":"main","repo":"Project","hostId":"local","agents":[
                {"paneKey":"running","state":"working","stateStartedAt":1000,"toolName":"Bash"},
                {"paneKey":"blocked","state":"blocked","stateStartedAt":2000,"toolName":"Bash",
                 "programStatus":{"state":"blocked","kind":"permission","message":"Waiting for confirmation"}}
            ]}
        ]}
        """.utf8))
        checkEqual(inventory.agents.map(\.detail), [nil, "Waiting for confirmation"])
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
        // Flat order interleaves projects and includes rows in folded groups.
        let mixed = [old, recent, other, middle, tieA]
        checkEqual(agentOrder(mixed, collapsed: [], groupedByProject: false), [tieA, other, recent, middle, old])
        checkEqual(agentOrder(Array(mixed.reversed()), collapsed: ["Z"], groupedByProject: false),
                   [tieA, other, recent, middle, old])
        checkEqual(agentOrder(mixed, collapsed: ["Z"]), [other])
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
    func testUnreadEvents() throws {
        func agent(_ session: String, _ state: AgentState, _ time: Double, sourceUnread: Bool? = nil, pane: String = "tab:leaf", workspace: String = "project") -> Agent {
            Agent(session: session, pane: pane, workspaceID: workspace, title: "Fictitious",
                  project: "project", workspace: "main", state: state,
                  since: Date(timeIntervalSince1970: time), sourceUnread: sourceUnread)
        }
        let conversations = (0..<10).map { agent("conversation-\($0)", .completed, 1) }
        var pending = Dictionary(uniqueKeysWithValues: conversations.prefix(3).map { ($0.id, $0.eventID) })
        checkEqual(UnreadEvents.count(in: conversations, unread: pending), 3)
        checkEqual(UnreadEvents.ordinaryAgents(in: conversations, unread: pending).count, 7)
        UnreadEvents.acknowledge(&pending, agent: conversations[0], eventID: conversations[0].eventID)
        checkEqual(UnreadEvents.count(in: conversations, unread: pending), 2)
        checkEqual(UnreadEvents.ordinaryAgents(in: conversations, unread: pending).count, 8)
        let attention = agent("attention", .needsApproval, 1)
        let failure = agent("failure", .error, 1)
        checkEqual(UnreadEvents.ordinaryAgents(in: conversations + [attention, failure], unread: pending).count, 8)
        let working = agent("a", .working, 1)
        let done = agent("a", .completed, 2)
        let other = agent("b", .completed, 2, sourceUnread: true)
        let old = [working.id: working.eventID]
        var unread = UnreadEvents.updated([:], previous: old, agents: [done, other], initialized: true)
        checkEqual(UnreadEvents.count(in: [done, other], unread: unread), 2)
        checkEqual(UnreadEvents.count(in: [other], unread: unread), 1) // hidden project excluded by caller
        let seen = [done.id: done.eventID, other.id: other.eventID]
        UnreadEvents.acknowledge(&unread, agent: done, eventID: done.eventID)
        checkEqual(UnreadEvents.count(in: [done, other], unread: unread), 1)
        // An Island click cannot override Orca's known unread state.
        checkEqual(UnreadEvents.acknowledge(&unread, agent: other, eventID: other.eventID), false)
        for initialized in [true, false] {
            checkEqual(UnreadEvents.updated(unread, previous: seen, agents: [done, other], initialized: initialized), [other.id: other.eventID])
        }
        // Orca marks the same event read outside Island, including while Island is not running.
        let otherRead = agent("b", .completed, 2, sourceUnread: false)
        checkEqual(otherRead.eventID, other.eventID)
        for initialized in [true, false] {
            let reconciled = UnreadEvents.updated(unread, previous: seen, agents: [done, otherRead], initialized: initialized)
            checkEqual(reconciled, [:])
            checkEqual(UnreadEvents.cleared(unread, current: reconciled), [other.eventID])
            checkEqual(UnreadEvents.updated(reconciled, previous: seen, agents: [done, other], initialized: initialized), [other.id: other.eventID])
        }
        // An event already read at its first poll is not a new unread notification.
        let doneRead = agent("a", .completed, 2, sourceUnread: false)
        checkEqual(UnreadEvents.updated([:], previous: old, agents: [doneRead], initialized: true), [:])
        // Missing source evidence preserves local state for the same event, rather than asserting it was read.
        let otherUnknown = agent("b", .completed, 2)
        checkEqual(UnreadEvents.updated(unread, previous: seen, agents: [otherUnknown], initialized: true), unread)
        checkEqual(UnreadEvents.updated([:], previous: seen, agents: [otherUnknown], initialized: true), [:])
        // Read status is independent of activity state and pending interventions.
        let runningUnread = agent("running", .working, 1, sourceUnread: true)
        let approvalRead = agent("approval", .needsApproval, 1, sourceUnread: false)
        let failureRead = agent("failed", .error, 1, sourceUnread: false)
        let active = [runningUnread, approvalRead, failureRead]
        let activeUnread = UnreadEvents.updated([:], previous: [:], agents: active, initialized: true)
        checkEqual(activeUnread, [runningUnread.id: runningUnread.eventID])
        checkEqual(active.filter { $0.isNotified(unread: UnreadEvents.contains($0, in: activeUnread)) }.count, 3)
        // Identical titles and sessions in distinct panes/worktrees do not clear one another.
        let duplicatePane = agent("b", .completed, 2, sourceUnread: true, pane: "tab:second")
        let duplicateWorkspace = agent("b", .completed, 2, sourceUnread: true, workspace: "other")
        let duplicates = UnreadEvents.updated(unread, previous: seen, agents: [otherRead, duplicatePane, duplicateWorkspace], initialized: true)
        checkEqual(duplicates, [duplicatePane.id: duplicatePane.eventID, duplicateWorkspace.id: duplicateWorkspace.eventID])
        checkEqual(UnreadEvents.cleared(unread, current: duplicates), [other.eventID])
        // First launch uses Orca evidence rather than marking every historical completion unread.
        checkEqual(UnreadEvents.updated([:], previous: [:], agents: [done, other], initialized: false), [other.id: other.eventID])
        // Upgrade from the former Unknown classification without flagging old read turns.
        let unknownA = agent("a", .unknown, 2)
        let unknownB = agent("b", .unknown, 2)
        let unknown = [unknownA.id: unknownA.eventID, unknownB.id: unknownB.eventID]
        checkEqual(UnreadEvents.updated([:], previous: unknown, agents: [done, other], initialized: false), [other.id: other.eventID])
        let next = agent("a", .completed, 3)
        unread = UnreadEvents.updated(unread, previous: seen, agents: [next], initialized: false)
        UnreadEvents.acknowledge(&unread, agent: next, eventID: done.eventID)
        checkEqual(unread, [next.id: next.eventID]) // delayed click cannot clear a newer completion
        checkEqual(UnreadEvents.updated(unread, previous: seen, agents: [working], initialized: true), [:])
        checkEqual(UnreadEvents.updated(unread, previous: seen, agents: [], initialized: true), [:])
        let inventory = try JSONDecoder().decode(Inventory.self, from: Data("""
        {"truncated":false,"worktrees":[{"worktreeId":"w","displayName":"main","repo":"demo","hostId":"local","agents":[
            {"paneKey":"tab:leaf","state":"done","stateStartedAt":1000,"mainAgent":{},"activity":{"status":"done","unread":true}},
            {"paneKey":"tab:read","state":"done","stateStartedAt":1000,"activity":{"status":"done","unread":false}},
            {"paneKey":"tab:missing","state":"done","stateStartedAt":1000,"activity":{"status":"done"}},
            {"paneKey":"tab:null","state":"done","stateStartedAt":1000,"activity":{"status":"done","unread":null}},
            {"paneKey":"tab:no-activity","state":"done","stateStartedAt":1000,"mainAgent":{"outcome":"success"}}
        ]}]}
        """.utf8))
        let decoded = inventory.agents[0]
        checkEqual(decoded.state, .completed)
        checkEqual(decoded.sourceUnread, true)
        checkEqual(inventory.agents.map(\.sourceUnread), [true, false, nil, nil, nil])
        checkEqual(UnreadEvents.updated([:], previous: [:], agents: [decoded], initialized: false), [decoded.id: decoded.eventID])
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
    func testConversationClosure() throws {
        func agent(session: String? = "session", pane: String = "tab:leaf", workspace: String = "workspace") -> Agent {
            Agent(session: session, pane: pane, workspaceID: workspace, title: "Fictitious",
                  project: "Demo", workspace: "main", state: .working, since: Date())
        }
        let target = agent()
        let places = try JSONDecoder().decode(Places.self, from: Data("""
        {"places":[
            {"orcaSessionId":"session","paneKey":"tab:leaf","worktreeId":"workspace","kind":"terminal","hostId":"local"},
            {"orcaSessionId":"session","paneKey":"tab:other","worktreeId":"workspace","kind":"terminal","hostId":"local"}
        ]}
        """.utf8))
        func terminals(_ rows: String, truncated: Bool = false) throws -> Terminals {
            try JSONDecoder().decode(Terminals.self, from: Data("""
            {"truncated":\(truncated),"terminals":[\(rows)]}
            """.utf8))
        }
        let exact = #"{"handle":"right","tabId":"tab","leafId":"leaf","worktreeId":"workspace","connected":true,"executionHostId":"local"}"#
        let sibling = #"{"handle":"sibling","tabId":"tab","leafId":"other","worktreeId":"workspace","connected":true,"executionHostId":"local"}"#
        let listed = try terminals(exact + "," + sibling)
        let resolved = ConversationClosure.terminal(for: target, places: places, terminals: listed)!
        checkEqual(resolved.handle, "right")
        checkEqual(ConversationClosure.terminal(for: agent(pane: "tab:other"), places: places, terminals: listed)?.handle, "sibling")
        for invalid in [agent(session: nil), agent(session: "another"), agent(pane: "structured-agent-session-native"), agent(workspace: "different")] {
            precondition(ConversationClosure.terminal(for: invalid, places: places, terminals: listed) == nil)
        }
        precondition(!ConversationClosure.isSupported(agent(session: nil)))
        let noTerminal = try JSONDecoder().decode(Inventory.self, from: Data("""
        {"truncated":false,"worktrees":[{"worktreeId":"workspace","displayName":"main","repo":"Demo","hostId":"local","agents":[
            {"paneKey":"tab:leaf","orcaSessionId":"session","state":"done","stateStartedAt":1000,"hasLivePty":false}
        ]}]}
        """.utf8)).agents[0]
        checkEqual(noTerminal.hasLivePty, false)
        precondition(!ConversationClosure.isSupported(noTerminal))
        precondition(!ConversationClosure.isSupported(agent(pane: "structured-agent-session-native")))
        checkEqual(ConversationClosure.terminal(for: target, places: places, terminals: try terminals(sibling)) == nil, true)
        checkEqual(ConversationClosure.terminal(for: target, places: places, terminals: try terminals(exact, truncated: true)) == nil, true)
        checkEqual(ConversationClosure.terminal(for: target, places: places, terminals: try terminals(exact + "," + exact)) == nil, true)
        let remote = exact.replacingOccurrences(of: "local", with: "remote")
        checkEqual(ConversationClosure.terminal(for: target, places: places, terminals: try terminals(remote)) == nil, true)
        let disconnected = exact.replacingOccurrences(of: "true", with: "false")
        checkEqual(ConversationClosure.terminal(for: target, places: places, terminals: try terminals(disconnected)) == nil, true)
        let orphan = exact.replacingOccurrences(of: "\"connected\":true", with: "\"connected\":true,\"orphaned\":true")
        checkEqual(ConversationClosure.terminal(for: target, places: places, terminals: try terminals(orphan)) == nil, true)
        let duplicateHandle = sibling.replacingOccurrences(of: "sibling", with: "right")
        checkEqual(ConversationClosure.terminal(for: target, places: places, terminals: try terminals(exact + "," + duplicateHandle)) == nil, true)
        // Removal must be confirmed by a complete fresh list, not just a successful receipt.
        checkEqual(ConversationClosure.isGone(resolved, from: try terminals(sibling)), true)
        checkEqual(ConversationClosure.isGone(resolved, from: listed), false)
        checkEqual(ConversationClosure.isGone(resolved, from: try terminals(sibling, truncated: true)), false)
        let replacement = exact.replacingOccurrences(of: "right", with: "replacement")
        checkEqual(ConversationClosure.isGone(resolved, from: try terminals(replacement)), false)
        func receipt(_ handle: String, _ tab: String, _ killed: Bool) throws -> TerminalClose {
            try JSONDecoder().decode(TerminalCloseResult.self, from: Data("""
            {"close":{"handle":"\(handle)","tabId":"\(tab)","ptyKilled":\(killed)}}
            """.utf8)).close
        }
        checkEqual(ConversationClosure.confirms(try receipt("right", "tab", true), terminal: resolved), true)
        checkEqual(!ConversationClosure.confirms(try receipt("sibling", "tab", true), terminal: resolved), true)
        checkEqual(!ConversationClosure.confirms(try receipt("right", "other-tab", true), terminal: resolved), true)
        checkEqual(!ConversationClosure.confirms(try receipt("right", "tab", false), terminal: resolved), true)
        precondition(ConversationClosure.shouldRemember(confirmed: true, suppress: true))
        precondition(!ConversationClosure.shouldRemember(confirmed: false, suppress: true))
        precondition(!ConversationClosure.shouldRemember(confirmed: true, suppress: false))
        precondition(!ConversationClosure.shouldRemember(confirmed: false, suppress: false))
    }

    func testMiddleClick() {
        let viewport = CGRect(x: 0, y: 0, width: 400, height: 300)
        let a = MiddleClickRow(agentID: "a", frame: CGRect(x: 10, y: -20, width: 380, height: 80))
        let b = MiddleClickRow(agentID: "b", frame: CGRect(x: 10, y: 70, width: 380, height: 80))
        let c = MiddleClickRow(agentID: "c", frame: CGRect(x: 10, y: 270, width: 380, height: 80))
        let rows = [a, b, c]
        func targets(_ x: CGFloat, _ y: CGFloat, in rows: [MiddleClickRow] = rows) -> [String] {
            MiddleClickLayout.targets(at: CGPoint(x: x, y: y), viewport: viewport, rows: rows)
        }
        checkEqual(targets(50, 30), ["a"])
        checkEqual(targets(50, 100), ["b"])
        checkEqual(targets(50, 280), ["c"])
        checkEqual(targets(50, -10), [])
        checkEqual(targets(50, 310), [])
        checkEqual(targets(50, 65), []) // spacing between rows
        checkEqual(targets(5, 100), []) // outside the row

        var press = MiddleClickPress()
        press.begin(candidates: targets(50, 100))
        checkEqual(press.end(candidates: targets(50, 100)), "b")
        checkEqual(press.end(candidates: targets(50, 100)), nil) // no second dispatch
        press.begin(candidates: targets(50, 100))
        checkEqual(press.end(candidates: targets(50, 30)), nil) // moved to another row
        press.begin(candidates: targets(50, 100))
        checkEqual(press.end(candidates: targets(50, 310)), nil) // released outside
        let overlapping = rows + [MiddleClickRow(agentID: "ambiguous", frame: b.frame)]
        press.begin(candidates: targets(50, 100, in: overlapping))
        checkEqual(press.end(candidates: targets(50, 100)), nil)
        press.begin(candidates: targets(50, 100))
        checkEqual(press.end(candidates: targets(50, 100, in: overlapping)), nil)
        press.begin(candidates: targets(50, 100), allowTarget: false)
        checkEqual(press.end(candidates: targets(50, 100)), nil) // double click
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
