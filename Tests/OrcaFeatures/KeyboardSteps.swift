import OrcaCore

func registerKeyboardSteps(_ s: Steps) {
    s.on(#"the island holds (\d+) notified agents?, (\d+) Slack drafts? and (\d+) reviews?"#) { w, g in
        w.counts = [.agents: Int(g[0])!, .slack: Int(g[1])!, .github: Int(g[2])!]
        w.keyboard = Keyboard.opening(counts: w.counts)
    }
    s.on(#"I press (\w+)"#) { w, g in
        let keys: [String: Keyboard.Key] = ["up": .up, "down": .down, "left": .left, "right": .right, "enter": .enter, "escape": .escape, "delete": .delete]
        guard let key = keys[g[0]] else { throw Failure("unknown key \(g[0])") }
        w.action = w.keyboard.press(key, counts: w.counts)
    }
    s.on(#"the selection is on (\w+) row (\d+)"#) { w, g in
        try check("\(w.keyboard.feed.rawValue) \(w.keyboard.index)", "\(g[0]) \(g[1])", "selection")
    }
    s.on(#"nothing happens"#) { w, _ in try check(w.action, Keyboard.Action.none, "action") }
    s.on(#"the island folds"#) { w, _ in try check(w.action, Keyboard.Action.collapse, "action") }
    s.on(#"(\w+) row (\d+) is opened"#) { w, g in try check(w.action, Keyboard.Action.open(Feed(rawValue: g[0])!, Int(g[1])!), "action") }
    s.on(#"(\w+) row (\d+) is marked as handled"#) { w, g in try check(w.action, Keyboard.Action.dismiss(Feed(rawValue: g[0])!, Int(g[1])!), "action") }
    s.on(#"the agents are walked in the order "(.*)""#) { w, g in
        try check(agentOrder(w.agents, collapsed: []).map(\.title).joined(separator: ", "), g[0], "agent order")
    }
}
