import Foundation
import OrcaCore

/// State shared by the steps of one scenario. Each PR that adds a category adds its fields here.
final class World {
    var agentRows: [[String: Any]] = []
    var agents: [Agent] = []
    var screens: [ScreenInfo] = []
    var chosenScreen = ""
    var inboxEntries: [[String: Any]] = []
    let inboxFile = FileManager.default.temporaryDirectory.appendingPathComponent("orca-island-\(UUID().uuidString).json")
}

/// Steps build the JSON `orca worktree ps` would return, then decode it through the real `Inventory`.
func registerAgentSteps(_ s: Steps) {
    s.on(#"a (\w+) agent "(.*)" is (\w+)"#) { w, g in
        w.agentRows.append(["paneKey": "tab:\(w.agentRows.count)", "agentType": g[0], "conversationName": g[1], "state": g[2], "stateStartedAt": 1000])
    }
    s.on(#"it is unread"#) { w, _ in w.agentRows[w.agentRows.count - 1]["activity"] = ["unread": true] }
    s.on(#"its last message is "(.*)""#) { w, g in w.agentRows[w.agentRows.count - 1]["lastAssistantMessage"] = g[0] }
    s.on(#"its outcome is (\w+)"#) { w, g in w.agentRows[w.agentRows.count - 1]["mainAgent"] = ["outcome": g[0]] }
    s.on(#"Orca Island reads the inventory"#) { w, _ in
        let workspace: [String: Any] = ["worktreeId": "w", "displayName": "main", "repo": "demo", "hostId": "local", "agents": w.agentRows]
        let data = try JSONSerialization.data(withJSONObject: ["worktrees": [workspace], "truncated": false])
        w.agents = try JSONDecoder().decode(Inventory.self, from: data).agents
    }
    s.on(#"the island lists (\d+) agents?"#) { w, g in try check(w.agents.count, Int(g[0])!, "agent count") }
    s.on(#"the agent "(.*)" is "(.*)""#) { w, g in
        try check(w.agents.first { $0.title == g[0] }?.state.rawValue, g[1], "state of \(g[0])")
    }
}
