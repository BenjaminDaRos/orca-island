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

/// A click must begin and end over exactly one identical target. A moved, hidden,
/// recycled or overlapping row cancels the gesture instead of selecting a neighbour.
public struct ClosePointer {
    public enum Kind: Equatable { case cross, row }
    public struct Target: Equatable {
        public let agentID: String
        public let kind: Kind
        public init(agentID: String, kind: Kind) { self.agentID = agentID; self.kind = kind }
    }
    private var pending: Target?
    private var capturedKind: Kind?
    public init() {}
    public var isCapturing: Bool { capturedKind != nil }

    public mutating func begin(kind: Kind, candidates: [Target], allowTarget: Bool = true) -> Bool {
        guard !candidates.isEmpty else { pending = nil; capturedKind = nil; return false }
        capturedKind = kind
        pending = allowTarget && candidates.count == 1 && candidates[0].kind == kind ? candidates[0] : nil
        return true
    }

    public mutating func end(kind: Kind, candidates: [Target]) -> (consumed: Bool, target: Target?) {
        guard capturedKind == kind else { return (false, nil) }
        defer { capturedKind = nil; pending = nil }
        guard let pending, candidates.count == 1, candidates[0] == pending else { return (true, nil) }
        return (true, pending)
    }
}
