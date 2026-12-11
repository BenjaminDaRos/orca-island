import Foundation

/// Projects follow their newest visible conversation, irrespective of its state.
public struct ConversationProject: Identifiable, Equatable, Sendable {
    public let id: String
    public let agents: [Agent]

    public static func ordered(from agents: [Agent]) -> [ConversationProject] {
        Dictionary(grouping: agents, by: \.project).map { project, rows in
            ConversationProject(id: project, agents: orderedByActivity(rows))
        }.sorted {
            // Every group is nonempty. Use Orca's activity timestamps, not the polling time.
            let lhs = $0.agents[0].lastActivity
            let rhs = $1.agents[0].lastActivity
            if lhs != rhs { return lhs > rhs }
            return $0.id < $1.id
        }
    }
}

/// Agents in display order. Folded projects are skipped in the grouped view.
public func agentOrder(_ agents: [Agent], collapsed: Set<String>, groupedByProject: Bool = true) -> [Agent] {
    if groupedByProject {
        return ConversationProject.ordered(from: agents).filter { !collapsed.contains($0.id) }.flatMap(\.agents)
    }
    return orderedByActivity(agents)
}

private func orderedByActivity(_ agents: [Agent]) -> [Agent] {
    agents.sorted {
        if $0.lastActivity != $1.lastActivity { return $0.lastActivity > $1.lastActivity }
        return $0.id < $1.id
    }
}

/// Agents of the projects the user did not turn off. An empty `hidden` set keeps everything (the default).
public func visibleAgents(_ agents: [Agent], hiding hidden: Set<String>) -> [Agent] {
    agents.filter { !hidden.contains($0.project) }
}
