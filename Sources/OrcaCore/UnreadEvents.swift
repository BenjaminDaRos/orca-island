/// Local acknowledgement of an Orca event, independent of whether navigation succeeded.
public enum UnreadEvents {
    public static func contains(_ agent: Agent, in unread: [String: String]) -> Bool {
        unread[agent.id] == agent.eventID
    }

    /// Keep only current events; repeated polls (including after a restart) cannot resurrect a read event.
    public static func updated(_ unread: [String: String], previous: [String: String],
                               agents: [Agent], initialized: Bool) -> [String: String] {
        var result: [String: String] = [:]
        for agent in agents where agent.state.important {
            // A newly supported classification of an already known turn is not a new completion.
            // For previously unknown turns, use Orca's unread signal instead of flagging old read conversations.
            let wasUnknown = previous[agent.id] == "\(agent.id)/\(AgentState.unknown.rawValue)/\(agent.since.timeIntervalSince1970)"
            let newEvent = previous[agent.id] != agent.eventID &&
                (wasUnknown ? (agent.sourceUnread || agent.state.needsPerson) :
                    (initialized || previous[agent.id] != nil || agent.sourceUnread || agent.state.needsPerson))
            if contains(agent, in: unread) || newEvent {
                result[agent.id] = agent.eventID
            }
        }
        return result
    }

    public static func acknowledge(_ unread: inout [String: String], agentID: String, eventID: String?) {
        if unread[agentID] == eventID { unread.removeValue(forKey: agentID) }
    }

    /// Conversations already read that do not need intervention; the regular indicator excludes the orange badge.
    public static func ordinaryAgents(in agents: [Agent], unread: [String: String]) -> [Agent] {
        agents.filter { !$0.isNotified(unread: contains($0, in: unread)) }
    }

    public static func count(in agents: [Agent], unread: [String: String]) -> Int {
        agents.filter { contains($0, in: unread) }.count
    }
}
