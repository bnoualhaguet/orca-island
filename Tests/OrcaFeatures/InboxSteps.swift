import Foundation
import OrcaCore

/// Inbox steps write the real `pending-validations.json` shape to a temp file and go through `Inbox`, as the app does.
func registerInboxSteps(_ s: Steps) {
    s.on(#"the inbox holds a (\w+) entry "([^"]*)""#) { w, g in
        // channel_id is a field the island does not model: dismissing must not lose it.
        w.inboxEntries.append(["kind": g[0], "title": g[0], "message": g[1], "at": "2026-12-10 09:\(10 + w.inboxEntries.count)", "link": "https://example.test/\(w.inboxEntries.count)", "channel_id": "C1"])
        try JSONSerialization.data(withJSONObject: w.inboxEntries).write(to: w.inboxFile)
    }
    // The automations store a PR URL (or a worktree path) in `worktree`, with no `link`.
    s.on(#"the inbox holds a (\w+) entry "(.*)" targeting "(.*)""#) { w, g in
        w.inboxEntries.append(["kind": g[0], "title": "org/repo#1", "message": g[1], "at": "2026-12-10 09:\(10 + w.inboxEntries.count)", "worktree": g[2]])
        try JSONSerialization.data(withJSONObject: w.inboxEntries).write(to: w.inboxFile)
    }
    s.on(#"opening "(.*)" goes to (a page|a worktree)"#) { w, g in
        let target = Inbox.read(w.inboxFile).first { $0.message == g[0] }?.target
        switch (target, g[1]) {
        case (.url?, "a page"), (.worktree?, "a worktree"): break
        default: throw Failure("unexpected target \(String(describing: target))")
        }
    }
    s.on(#"the inbox is missing"#) { w, _ in try? FileManager.default.removeItem(at: w.inboxFile) }
    s.on(#"the island lists (\d+) (\w+) items?"#) { w, g in
        let feed = Feed(rawValue: g[1])!
        try check(Inbox.read(w.inboxFile).filter { $0.kind == feed.inboxKind }.count, Int(g[0])!, "\(g[1]) items")
    }
    s.on(#"I mark "(.*)" as handled"#) { w, g in
        guard let item = Inbox.read(w.inboxFile).first(where: { $0.message == g[0] }) else { throw Failure("no item \(g[0])") }
        try Inbox.dismiss(item.id, at: w.inboxFile)
    }
    s.on(#"the inbox file still holds (\d+) entr(?:y|ies) with their channel"#) { w, g in
        let entries = try JSONSerialization.jsonObject(with: Data(contentsOf: w.inboxFile)) as! [[String: Any]]
        try check(entries.count, Int(g[0])!, "entries")
        try check(entries.allSatisfy { $0["channel_id"] as? String == "C1" }, true, "channel_id kept")
    }
}

func registerSlackSteps(_ s: Steps) {
    registerInboxSteps(s)
}
