import Foundation

/// Keyboard driving of the island: which feed and row is selected, and what a key does. Pure, so it is testable.
public struct Keyboard: Equatable, Sendable {
    public enum Key: Sendable {
        case up, down, left, right, enter, escape, delete
        public init?(keyCode: UInt16) {
            switch keyCode {
            case 126: self = .up
            case 125: self = .down
            case 123: self = .left
            case 124: self = .right
            case 36, 76: self = .enter
            case 53: self = .escape
            case 51, 117: self = .delete
            default: return nil
            }
        }
    }
    public enum Action: Equatable, Sendable {
        case none, collapse
        case open(Feed, Int)
        case dismiss(Feed, Int)
    }

    public var feed: Feed
    public var index: Int

    public init(feed: Feed, index: Int = 0) { self.feed = feed; self.index = index }

    /// Starts on the first feed that has something notified, else on the agents.
    public static func opening(counts: [Feed: Int]) -> Keyboard {
        Keyboard(feed: Feed.allCases.first { (counts[$0] ?? 0) > 0 } ?? .agents)
    }

    public mutating func press(_ key: Key, counts: [Feed: Int]) -> Action {
        let count = counts[feed] ?? 0
        let row = max(0, min(index, count - 1))
        switch key {
        case .up: index = max(0, row - 1)
        case .down: index = row + 1 < count ? row + 1 : row
        case .left, .right:
            let all = Feed.allCases, at = all.firstIndex(of: feed) ?? 0
            feed = all[(at + (key == .right ? 1 : all.count - 1)) % all.count]
            index = 0
        case .enter: return count > 0 ? .open(feed, row) : .none
        case .delete: return count > 0 && feed.inboxKind != nil ? .dismiss(feed, row) : .none
        case .escape: return .collapse
        }
        return .none
    }
}

/// Agents in the order the list shows them (latest activity), folded projects left out.
public func agentOrder(_ agents: [Agent], collapsed: Set<String>) -> [Agent] {
    ConversationProject.ordered(from: agents).filter { !collapsed.contains($0.id) }.flatMap(\.agents)
}
