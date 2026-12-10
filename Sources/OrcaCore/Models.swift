import Foundation

public enum AgentState: String, CaseIterable, Sendable {
    case needsInput = "Needs Input"
    case needsApproval = "Needs Approval"
    case attention = "Needs Attention"
    case completed = "Completed"
    case error = "Error"
    case working = "Working"
    case idle = "Idle"
    case unknown = "Unknown"

    public var important: Bool {
        [.needsInput, .needsApproval, .attention, .completed, .error].contains(self)
    }
    public var needsPerson: Bool {
        [.needsInput, .needsApproval, .attention].contains(self)
    }
}

/// What the island tracks. The compact bar shows one chip per category, so each kind of work stays distinguishable.
public enum Feed: String, CaseIterable, Sendable {
    case agents
    case slack
    case github

    /// The `kind` of the inbox entries this feed shows; agents come from Orca itself.
    public var inboxKind: String? {
        switch self {
        case .agents: nil
        case .slack: "slack"
        case .github: "review"
        }
    }
}

/// A finished turn only waits on a person when its last words ask a question: a plain report needs nothing.
public func asksQuestion(_ message: String?) -> Bool {
    let signature = /(?im)^.*created using .*anthropic.*$/
    return (message ?? "").replacing(signature, with: "").trimmingCharacters(in: .whitespacesAndNewlines).suffix(500).contains("?")
}

public struct Agent: Identifiable, Equatable, Sendable {
    public let session: String?
    public let pane: String
    public let workspaceID: String
    public let title: String
    public let project: String
    public let workspace: String
    public var state: AgentState
    public let since: Date
    public let detail: String?
    public var id: String { "\(session ?? "-")/\(workspaceID)/\(pane)" }
    public var eventID: String { "\(id)/\(state.rawValue)/\(since.timeIntervalSince1970)" }
    public var isChat: Bool { pane.hasPrefix("structured-agent-session-") }

    public init(session: String?, pane: String, workspaceID: String, title: String, project: String,
                workspace: String, state: AgentState, since: Date, detail: String? = nil) {
        self.session = session; self.pane = pane; self.workspaceID = workspaceID
        self.title = title; self.project = project; self.workspace = workspace
        self.state = state; self.since = since; self.detail = detail
    }
}

public struct Envelope<T: Decodable>: Decodable {
    public let ok: Bool
    public let result: T?
}
public struct Inventory: Decodable, Sendable {
    public let worktrees: [Workspace]
    public let truncated: Bool
    public var agents: [Agent] {
        worktrees.filter { $0.hostId == "local" }.flatMap { workspace in
            workspace.agents.map { row in
                Agent(session: row.orcaSessionId, pane: row.paneKey, workspaceID: workspace.worktreeId,
                      title: row.conversationName ?? row.activity?.title ?? row.displayName ?? row.taskTitle ?? row.agentType?.capitalized ?? "Agent",
                      project: workspace.repo, workspace: workspace.displayName,
                      state: row.classification, since: Date(timeIntervalSince1970: row.stateStartedAt / 1000),
                      detail: row.programStatus?.message ?? row.toolName)
            }
        }
    }
}
public struct Workspace: Decodable, Sendable {
    let worktreeId, displayName, repo: String
    let hostId: String?
    let agents: [Row]
}
public struct Row: Decodable, Sendable {
    let paneKey, state: String
    let orcaSessionId, agentType, conversationName, displayName, taskTitle, toolName, lastAssistantMessage: String?
    let stateStartedAt: Double
    let mainAgent: Outcome?
    let activity: Activity?
    let programStatus: Program?
    let agentWait: Wait?
    let restoredUnconfirmed: Bool?
    struct Outcome: Decodable, Sendable { let outcome: String? }
    struct Activity: Decodable, Sendable { let status, title: String?; let unread: Bool? }
    struct Program: Decodable, Sendable { let state, kind, message: String? }
    struct Wait: Decodable, Sendable { let source: String; let reason: String? }

    public var classification: AgentState {
        if restoredUnconfirmed == true || ["unverifiable", "unconfirmed"].contains(activity?.status ?? "") { return .unknown }
        if state == "waiting" || state == "blocked" {
            if programStatus?.state == "blocked" {
                if programStatus?.kind == "permission" { return .needsApproval }
                if programStatus?.kind == "question" { return .needsInput }
            }
            if agentWait?.source == "hook", agentWait?.reason == "agent-approval-prompt" { return .needsApproval }
            return .attention
        }
        if state == "working" { return .working }
        if state == "done" {
            if mainAgent?.outcome == "failure" || activity?.status == "failed" { return .error }
            // A Claude Code agent that ends its turn with a question is `done` in Orca: the unread flag is the only signal.
            if activity?.unread == true, asksQuestion(lastAssistantMessage) { return .needsInput }
            if mainAgent?.outcome == "success" { return .completed }
            if activity?.status == "idle" || programStatus?.state == "idle" { return .idle }
        }
        return .unknown
    }
}
public struct Places: Decodable, Sendable {
    public let places: [Place]
}
public struct Place: Decodable, Sendable {
    public let paneKey, worktreeId, kind: String
    public let orcaSessionId, hostId: String?
}
public struct Terminals: Decodable, Sendable {
    public let terminals: [Terminal]
    public let truncated: Bool
}
public struct Terminal: Decodable, Sendable {
    public let handle, tabId, leafId, worktreeId: String?
    public let connected: Bool
    public let executionHostId: String?
}
public struct FocusResult: Decodable, Sendable {
    public let focus: Focus
}
public struct Focus: Decodable, Sendable {
    public let handle, tabId, worktreeId: String
    public let navigated: Bool
}

public enum Navigation {
    public static func contains(_ agent: Agent, in places: Places) -> Bool {
        guard let session = agent.session, !agent.isChat else { return false }
        return places.places.contains {
            $0.orcaSessionId == session && $0.paneKey == agent.pane && $0.worktreeId == agent.workspaceID &&
                $0.kind == "terminal" && $0.hostId == "local"
        }
    }
    public static func terminal(for agent: Agent, places: Places, terminals: Terminals) -> Terminal? {
        guard !terminals.truncated, contains(agent, in: places) else { return nil }
        let matches = terminals.terminals.filter {
            guard let tab = $0.tabId, let leaf = $0.leafId, $0.handle != nil else { return false }
            return $0.connected && $0.executionHostId == "local" && $0.worktreeId == agent.workspaceID &&
                "\(tab):\(leaf)" == agent.pane
        }
        return matches.count == 1 ? matches.first : nil
    }
    public static func confirms(_ focus: Focus, terminal: Terminal) -> Bool {
        focus.navigated && focus.handle == terminal.handle && focus.tabId == terminal.tabId &&
            focus.worktreeId == terminal.worktreeId
    }
}
