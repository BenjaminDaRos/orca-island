import Foundation
import OrcaCore

@main struct CoreTests {
    static func main() throws {
        try CoreTests().testEvidence()
        try CoreTests().testNavigation()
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
    }
}

func checkEqual<T: Equatable>(_ a: T, _ b: T) { precondition(a == b, "\(a) != \(b)") }
