import Foundation

/// Only the exact local terminal pane may be closed; never fall back to a worktree or a whole tab.
public enum ConversationClosure {
    public static func isSupported(_ agent: Agent) -> Bool {
        agent.session?.isEmpty == false && !agent.isChat && agent.pane.contains(":") && agent.hasLivePty != false
    }

    public static func terminal(for agent: Agent, places: Places, terminals: Terminals) -> Terminal? {
        guard isSupported(agent) else { return nil }
        let exactPlaces = places.places.filter {
            $0.orcaSessionId == agent.session && $0.paneKey == agent.pane && $0.worktreeId == agent.workspaceID &&
                $0.kind == "terminal" && $0.hostId == "local"
        }
        guard exactPlaces.count == 1,
              let terminal = Navigation.terminal(for: agent, places: places, terminals: terminals),
              terminal.orphaned != true,
              let handle = terminal.handle, !handle.isEmpty,
              terminals.terminals.filter({ $0.handle == handle }).count == 1 else { return nil }
        return terminal
    }

    public static func confirms(_ result: TerminalClose, terminal: Terminal) -> Bool {
        result.ptyKilled && result.handle == terminal.handle && result.tabId == terminal.tabId
    }

    /// A matching receipt alone is not enough: prove the target is no longer listed.
    public static func isGone(_ terminal: Terminal, from current: Terminals) -> Bool {
        guard !current.truncated else { return false }
        return !current.terminals.contains {
            $0.handle == terminal.handle ||
                ($0.worktreeId == terminal.worktreeId && $0.tabId == terminal.tabId && $0.leafId == terminal.leafId)
        }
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

/// A middle click must start and finish on the same unambiguous row identity.
public struct MiddleClickPress {
    private var pending: String?
    public init() {}

    public mutating func begin(candidates: [String], allowTarget: Bool = true) {
        pending = allowTarget && candidates.count == 1 ? candidates[0] : nil
    }

    public mutating func end(candidates: [String]) -> String? {
        defer { pending = nil }
        guard let pending, candidates == [pending] else { return nil }
        return pending
    }
}

/// Geometry in viewport coordinates. Offscreen rows, clips and overlapping rows are never
/// guessed; a middle click can only target one visible row.
public struct MiddleClickRow: Equatable, Sendable {
    public let agentID: String
    public let frame: CGRect
    public init(agentID: String, frame: CGRect) {
        self.agentID = agentID
        self.frame = frame
    }
}

public enum MiddleClickLayout {
    public static func targets(at point: CGPoint, viewport: CGRect, rows: [MiddleClickRow]) -> [String] {
        guard !viewport.isNull, viewport.contains(point) else { return [] }
        return rows.filter { $0.frame.intersection(viewport).contains(point) }
            .map(\.agentID)
    }
}
