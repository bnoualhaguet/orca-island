import Foundation

/// A validation I owe, written by the Orca automations in `pending-validations.json` (Slack drafts, PR reviews).
public struct InboxItem: Decodable, Equatable, Identifiable, Sendable {
    public let kind, title, message, at: String
    public let link, worktree: String?
    public var id: String { Inbox.id(kind: kind, at: at, title: title, message: message) }
}

/// Where a click on an inbox entry goes: a web page (Slack thread, PR) or the Orca worktree of the agent that asked.
public enum Target: Equatable, Sendable {
    case url(URL)
    case worktree(String)
}

extension InboxItem {
    public var target: Target? {
        let raw = link ?? worktree ?? ""
        if raw.hasPrefix("https://"), let url = URL(string: raw) { return .url(url) }
        return raw.isEmpty ? nil : .worktree(raw)
    }
}

public enum Inbox {
    public static var defaultURL: URL {
        let home = ProcessInfo.processInfo.environment["ORCA_AUTOMATIONS_HOME"].map { NSString(string: $0).expandingTildeInPath }
            ?? NSHomeDirectory() + "/.config/orca-automations"
        return URL(fileURLWithPath: home).appendingPathComponent("pending-validations.json")
    }

    static func id(kind: String, at: String, title: String, message: String) -> String { [kind, at, title, message].joined(separator: "|") }

    /// Missing or unreadable file means an empty inbox, never an error: the automations may not have run yet.
    public static func read(_ url: URL = defaultURL) -> [InboxItem] {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode([InboxItem].self, from: $0) } ?? []
    }

    /// Drops one item, keeping every other entry byte-for-byte meaningful (unknown fields such as `channel_id` survive).
    /// shortcut: read-modify-write without a lock, an automation writing at the same instant could be lost; upgrade with file coordination.
    public static func dismiss(_ id: String, at url: URL = defaultURL) throws {
        guard let data = try? Data(contentsOf: url), let entries = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
        let kept = entries.filter { e in
            let field = { (k: String) in e[k] as? String ?? "" }
            return Inbox.id(kind: field("kind"), at: field("at"), title: field("title"), message: field("message")) != id
        }
        try JSONSerialization.data(withJSONObject: kept, options: [.prettyPrinted, .sortedKeys]).write(to: url, options: .atomic)
    }
}
