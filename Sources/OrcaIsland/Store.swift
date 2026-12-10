import AppKit
import SwiftUI
import UserNotifications
import OrcaCore

@MainActor final class Store: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = Store()
    @Published var agents: [Agent] = []
    @Published var inbox: [InboxItem] = []
    @Published var unread: [String: String] = [:]
    @Published var connection = "Connexion…"
    @Published var error: String?
    @Published var lastNavigation: String?
    @Published var demo = false
    @Published var navigationInProgress = false
    @Published var collapsedProjects = Set(UserDefaults.standard.stringArray(forKey: "collapsedProjects") ?? []) {
        didSet { UserDefaults.standard.set(collapsedProjects.sorted(), forKey: "collapsedProjects") }
    }
    @AppStorage("silent") var silent = false
    @Published var notch = UserDefaults.standard.object(forKey: "notch") as? Bool ?? true {
        didSet { UserDefaults.standard.set(notch, forKey: "notch") }
    }
    /// Name of the screen the island sits on; empty = automatic (the one with a notch).
    @Published var screenName = UserDefaults.standard.string(forKey: "screenName") ?? "" {
        didSet { UserDefaults.standard.set(screenName, forKey: "screenName") }
    }
    @AppStorage("notifications") var notifications = true
    @AppStorage("notifyCompleted") var notifyCompleted = true
    @AppStorage("notifyInput") var notifyInput = true
    @AppStorage("notifyApproval") var notifyApproval = true
    @AppStorage("notifyError") var notifyError = true
    private var initialized = false
    private var lastEvents: [String: String] = [:]
    private var refreshing = false
    private var generation = 0
    private var loop: Task<Void, Never>?

    var attention: Int { agents.filter { $0.state.needsPerson }.count }
    var pending: Int { unread.count }
    var working: Int { agents.filter { $0.state == .working }.count }

    func items(_ feed: Feed) -> [InboxItem] { inbox.filter { $0.kind == feed.inboxKind } }

    func open(_ item: InboxItem) {
        switch item.target {
        case .url(let url): NSWorkspace.shared.open(url)
        case .worktree(let path):
            Task {
                _ = try? await CLI.call(["worktree", "activate", "--worktree", "path:" + path], as: Ignored.self)
                if let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.stablyai.orca").first { app.unhide(); app.activate() }
            }
        case nil: break
        }
    }

    func dismiss(_ item: InboxItem) {
        try? Inbox.dismiss(item.id)
        inbox = Inbox.read()
    }

    func start() {
        guard loop == nil else { return }
        UNUserNotificationCenter.current().delegate = self
        unread = UserDefaults.standard.dictionary(forKey: "unread") as? [String: String] ?? [:]
        lastEvents = UserDefaults.standard.dictionary(forKey: "lastEvents") as? [String: String] ?? [:]
        loop = Task {
            while !Task.isCancelled {
                inbox = Inbox.read()
                await refresh()
                try? await Task.sleep(for: .seconds(connection == "Orca connecté" ? 5 : 15))
            }
        }
    }

    func refresh() async {
        guard !demo, !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        let version = generation
        do {
            let inventory = try await CLI.call(["worktree", "ps", "--agent-wait"], as: Inventory.self)
            guard version == generation else { return }
            guard !inventory.truncated else { throw OrcaError.incomplete }
            accept(inventory.agents)
            connection = "Orca connecté"
        } catch {
            guard version == generation else { return }
            connection = error.localizedDescription
            agents = agents.map { var agent = $0; agent.state = .unknown; return agent }
        }
    }

    private func accept(_ next: [Agent]) {
        let old = lastEvents
        for agent in next where agent.state.important {
            if old[agent.id] != agent.eventID {
                let shouldNotify = initialized || agent.state.needsPerson
                if shouldNotify {
                    unread[agent.id] = agent.eventID
                    if !demo && notifications && initialized && notificationEnabled(agent.state) { notify(agent) }
                }
            }
        }
        agents = next
        lastEvents = Dictionary(next.map { ($0.id, $0.eventID) }, uniquingKeysWith: { first, _ in first })
        initialized = true
        persist()
    }

    private func persist() {
        guard !demo else { return }
        UserDefaults.standard.set(unread, forKey: "unread")
        UserDefaults.standard.set(lastEvents, forKey: "lastEvents")
    }

    func setDemo(_ value: Bool) {
        guard !navigationInProgress else { return }
        generation += 1
        error = nil
        lastNavigation = nil
        demo = value
        initialized = false
        unread = [:]
        agents = []
        lastEvents = [:]
        if value {
            connection = "MODE DÉMONSTRATION"
            initialized = true
            accept(AgentState.allCases.enumerated().map { index, state in
                Agent(session: "demo-\(index)", pane: "demo", workspaceID: "demo", title:
                      ["Choisir le périmètre de recherche", "Autoriser la compilation", "Confirmer une décision",
                       "Tests de synchronisation", "Corriger la compilation", "Refactorisation du module",
                       "Préparer la prochaine tâche", "Session déconnectée"][index],
                      project: "Projet fictif", workspace: "main", state: state,
                      since: Date().addingTimeInterval(Double(-index * 45)))
            })
        } else {
            connection = "Connexion…"
            unread = UserDefaults.standard.dictionary(forKey: "unread") as? [String: String] ?? [:]
            lastEvents = UserDefaults.standard.dictionary(forKey: "lastEvents") as? [String: String] ?? [:]
        }
    }

    func showSettings() {
        SettingsWindow.shared.show(store: self)
    }

    func requestNotifications() {
        Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) }
    }
    private func notificationEnabled(_ state: AgentState) -> Bool {
        switch state {
        case .completed: notifyCompleted
        case .needsInput, .attention: notifyInput
        case .needsApproval: notifyApproval
        case .error: notifyError
        default: false
        }
    }
    private func notify(_ agent: Agent) {
        let content = UNMutableNotificationContent()
        content.title = agent.state.rawValue
        content.body = agent.title + " · " + agent.project
        content.userInfo = ["agent": agent.id, "event": agent.eventID]
        if !silent { content.sound = .default }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: agent.eventID, content: content, trigger: nil))
    }

    func navigate(_ agent: Agent, event: String? = nil) async {
        guard !navigationInProgress else { return }
        error = nil
        lastNavigation = nil
        navigationInProgress = true
        defer { navigationInProgress = false }
        let targetEvent = event ?? unread[agent.id]
        if demo {
            if unread[agent.id] == targetEvent { unread.removeValue(forKey: agent.id) }
            lastNavigation = "Simulation uniquement"
            return
        }
        do {
            guard let session = agent.session, !agent.isChat else { throw OrcaError.navigation }
            let places = try await CLI.call(["agent", "show", "orca_session_id:" + session], as: Places.self)
            let terminals = try await CLI.call(["terminal", "list", "--worktree", agent.workspaceID.hasPrefix("folder:") ? agent.workspaceID : "id:" + agent.workspaceID], as: Terminals.self)
            guard let terminal = Navigation.terminal(for: agent, places: places, terminals: terminals),
                  let handle = terminal.handle else { throw OrcaError.navigation }
            guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.stablyai.orca").first(where: { $0.bundleURL?.path == "/Applications/Orca.app" }) else { throw OrcaError.navigation }
            let focus = try await CLI.call(["terminal", "switch", "--terminal", handle], as: FocusResult.self)
            guard Navigation.confirms(focus.focus, terminal: terminal) else { throw OrcaError.navigation }
            let confirmedPlaces = try await CLI.call(["agent", "show", "orca_session_id:" + session], as: Places.self)
            guard Navigation.contains(agent, in: confirmedPlaces) else { throw OrcaError.navigation }
            app.unhide()
            guard app.activate() || app.isActive else { throw OrcaError.navigation }
            // Activation is asynchronous; acceptance of the request is not evidence of foreground.
            for _ in 0..<10 where !app.isActive { try? await Task.sleep(for: .milliseconds(100)) }
            guard app.isActive else { throw OrcaError.navigation }
            if unread[agent.id] == targetEvent { unread.removeValue(forKey: agent.id) }
            if let targetEvent { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [targetEvent]) }
            persist()
            lastNavigation = "Navigation confirmée : " + agent.title
            error = nil
        } catch { self.error = error.localizedDescription + " — événement non consulté." }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let id = response.notification.request.content.userInfo["agent"] as? String
        let event = response.notification.request.content.userInfo["event"] as? String
        await openNotification(id: id, event: event)
    }
    private func openNotification(id: String?, event: String?) async {
        if !demo && agents.isEmpty {
            if refreshing {
                for _ in 0..<20 where refreshing { try? await Task.sleep(for: .milliseconds(100)) }
            } else { await refresh() }
        }
        guard !demo, let agent = agents.first(where: { $0.id == id }) else {
            error = "Session indisponible ; notification non consultée."
            return
        }
        await navigate(agent, event: event)
    }
}
