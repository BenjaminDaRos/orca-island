import Foundation
import OrcaCore

/// State shared by the steps of one scenario. Each PR that adds a category adds its fields here.
final class World {
    var agentRows: [[String: Any]] = []
    var agents: [Agent] = []
    var unreadEvents: [String: String] = [:]
    var previousEvents: [String: String] = [:]
    var initialized = false
    var counts: [Feed: Int] = [:]
    var keyboard = Keyboard(feed: .agents)
    var action = Keyboard.Action.none
    var screens: [ScreenInfo] = []
    var chosenScreen = ""
    var inboxEntries: [[String: Any]] = []
    let inboxFile = FileManager.default.temporaryDirectory.appendingPathComponent("orca-island-\(UUID().uuidString).json")
}

/// Steps build the JSON `orca worktree ps` would return, then decode it through the real `Inventory`.
func registerAgentSteps(_ s: Steps) {
    s.on(#"a (\w+) agent "(.*)" is (\w+)"#) { w, g in
        w.agentRows.append(["paneKey": "tab:\(w.agentRows.count)", "agentType": g[0], "conversationName": g[1], "state": g[2], "stateStartedAt": 1000])
    }
    s.on(#"its last activity is (\d+)"#) { w, g in w.agentRows[w.agentRows.count - 1]["updatedAt"] = Int(g[0])! }
    s.on(#"it has a working subagent"#) { w, _ in w.agentRows[w.agentRows.count - 1]["subagents"] = [["id": "sub", "state": "working"]] }
    s.on(#"it has a finished subagent"#) { w, _ in w.agentRows[w.agentRows.count - 1]["subagents"] = [["id": "sub", "state": "done"]] }
    s.on(#"it is unread"#) { w, _ in w.agentRows[w.agentRows.count - 1]["activity"] = ["unread": true] }
    s.on(#"Orca marks "(.*)" as (read|unread)"#) { w, g in
        guard let index = w.agentRows.firstIndex(where: { $0["conversationName"] as? String == g[0] }) else {
            fatalError("Missing fictitious conversation")
        }
        w.agentRows[index]["activity"] = ["unread": g[1] == "unread"]
    }
    s.on(#"its last message is "(.*)""#) { w, g in w.agentRows[w.agentRows.count - 1]["lastAssistantMessage"] = g[0] }
    s.on(#"its outcome is (\w+)"#) { w, g in w.agentRows[w.agentRows.count - 1]["mainAgent"] = ["outcome": g[0]] }
    s.on(#"Orca Island reads the inventory"#) { w, _ in
        let workspace: [String: Any] = ["worktreeId": "w", "displayName": "main", "repo": "demo", "hostId": "local", "agents": w.agentRows]
        let data = try JSONSerialization.data(withJSONObject: ["worktrees": [workspace], "truncated": false])
        w.agents = try JSONDecoder().decode(Inventory.self, from: data).agents
        w.unreadEvents = UnreadEvents.updated(w.unreadEvents, previous: w.previousEvents, agents: w.agents, initialized: w.initialized)
        w.previousEvents = Dictionary(uniqueKeysWithValues: w.agents.map { ($0.id, $0.eventID) })
        w.initialized = true
    }
    s.on(#"the island lists (\d+) agents?"#) { w, g in try check(w.agents.count, Int(g[0])!, "agent count") }
    s.on(#"the agent "(.*)" is "(.*)""#) { w, g in
        try check(w.agents.first { $0.title == g[0] }?.state.rawValue, g[1], "state of \(g[0])")
    }
}

func registerFocusSteps(_ s: Steps) {
    s.on(#"the agents feed shows (\d+) notified agents?"#) { w, g in
        try check(w.agents.filter { $0.isNotified(unread: UnreadEvents.contains($0, in: w.unreadEvents)) }.count, Int(g[0])!, "notified agents")
    }
    s.on(#"the island counts (\d+) unread conversations?"#) { w, g in
        try check(UnreadEvents.count(in: w.agents, unread: w.unreadEvents), Int(g[0])!, "unread count")
    }
    s.on(#"the island counts (\d+) ordinary conversations?"#) { w, g in
        try check(UnreadEvents.ordinaryAgents(in: w.agents, unread: w.unreadEvents).count, Int(g[0])!, "ordinary count")
    }
}

func registerKindSteps(_ s: Steps) {
    s.on(#"the agents chip shows the (\w+) icon"#) { w, g in
        try check(leadKind(of: w.agents)?.rawValue ?? "none", g[0], "chip kind")
    }
}
