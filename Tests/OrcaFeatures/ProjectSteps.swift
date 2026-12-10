import Foundation
import OrcaCore

private func names(_ list: String) -> [String] { list.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } }

func registerProjectSteps(_ s: Steps) {
    s.on(#"agents in the projects "(.*)""#) { w, g in
        w.agents = names(g[0]).map { Agent(session: "s-\($0)", pane: "p", workspaceID: "w", title: $0, project: $0, workspace: "main", state: .working, since: Date()) }
    }
    s.on(#"Orca Island hides no project"#) { w, _ in w.agents = visibleAgents(w.agents, hiding: []) }
    s.on(#"Orca Island hides the projects "(.*)""#) { w, g in w.agents = visibleAgents(w.agents, hiding: Set(names(g[0]))) }
    s.on(#"the island shows the projects "(.*)""#) { w, g in
        try check(w.agents.map(\.project).sorted().joined(separator: ","), names(g[0]).sorted().joined(separator: ","), "visible projects")
    }
}
