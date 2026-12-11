/// Reconcile Orca's read status with local event tracking when no source status is available.
public enum UnreadEvents {
    public static func contains(_ agent: Agent, in unread: [String: String]) -> Bool {
        unread[agent.id] == agent.eventID
    }

    /// Explicit read/unread evidence from Orca wins over locally persisted events, even for the same turn.
    /// Without that evidence, repeated polls (including after a restart) preserve local acknowledgements.
    public static func updated(_ unread: [String: String], previous: [String: String],
                               agents: [Agent], initialized: Bool) -> [String: String] {
        var result: [String: String] = [:]
        for agent in agents {
            if let sourceUnread = agent.sourceUnread {
                if sourceUnread { result[agent.id] = agent.eventID }
                continue
            }
            guard agent.state.important else { continue }
            // A newly supported classification of an already known turn is not a new completion.
            // Without read evidence, do not flag old completions merely because their classification changed.
            let wasUnknown = previous[agent.id] == "\(agent.id)/\(AgentState.unknown.rawValue)/\(agent.since.timeIntervalSince1970)"
            let newEvent = previous[agent.id] != agent.eventID &&
                (wasUnknown ? agent.state.needsPerson :
                    (initialized || previous[agent.id] != nil || agent.state.needsPerson))
            if contains(agent, in: unread) || newEvent {
                result[agent.id] = agent.eventID
            }
        }
        return result
    }

    /// A click is a local acknowledgement only if Orca does not report its own read status.
    @discardableResult
    public static func acknowledge(_ unread: inout [String: String], agent: Agent, eventID: String) -> Bool {
        guard agent.sourceUnread == nil, agent.eventID == eventID, unread[agent.id] == eventID else { return false }
        unread.removeValue(forKey: agent.id)
        return true
    }

    /// Notifications for events that are no longer unread should no longer appear in Notification Center.
    public static func cleared(_ previous: [String: String], current: [String: String]) -> [String] {
        previous.compactMap { id, event in current[id] == event ? nil : event }
    }

    /// Conversations already read that do not need intervention; the regular indicator excludes the orange badge.
    public static func ordinaryAgents(in agents: [Agent], unread: [String: String]) -> [Agent] {
        agents.filter { !$0.isNotified(unread: contains($0, in: unread)) }
    }

    public static func count(in agents: [Agent], unread: [String: String]) -> Int {
        agents.filter { contains($0, in: unread) }.count
    }
}
