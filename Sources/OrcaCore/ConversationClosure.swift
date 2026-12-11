import Foundation

/// Only the exact local terminal pane may be closed; never fall back to a worktree or a whole tab.
public enum ConversationClosure {
    public static func isSupported(_ agent: Agent) -> Bool {
        agent.session?.isEmpty == false && !agent.isChat && agent.pane.contains(":")
    }

    public static func terminal(for agent: Agent, places: Places, terminals: Terminals) -> Terminal? {
        guard isSupported(agent) else { return nil }
        return Navigation.terminal(for: agent, places: places, terminals: terminals)
    }

    public static func confirms(_ result: TerminalClose, terminal: Terminal) -> Bool {
        result.ptyKilled && result.handle == terminal.handle && result.tabId == terminal.tabId
    }

    /// A cancelled confirmation never changes the preference.
    public static func shouldRemember(confirmed: Bool, suppress: Bool) -> Bool {
        confirmed && suppress
    }
}

public struct TerminalCloseResult: Decodable, Sendable {
    public let close: TerminalClose
}

public struct TerminalClose: Decodable, Sendable {
    public let handle, tabId: String
    public let ptyKilled: Bool
}
