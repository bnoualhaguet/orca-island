import AppKit
import SwiftUI
import OrcaCore

extension AgentState {
    var color: Color {
        switch self {
        case .needsInput, .needsApproval, .attention: Color(red: 0.94, green: 0.65, blue: 0.24)
        case .completed: Color(red: 0.21, green: 0.79, blue: 0.49)
        case .working: Color(red: 0.33, green: 0.61, blue: 0.96)
        case .error: Color(red: 1, green: 0.36, blue: 0.36)
        default: .gray
        }
    }
    var icon: String {
        switch self {
        case .needsInput, .attention: "bubble.left"
        case .needsApproval: "hand.raised"
        case .completed: "checkmark.circle.fill"
        case .working: "circle.dotted"
        case .error: "exclamationmark.circle.fill"
        default: "circle"
        }
    }
}

struct AgentList: View {
    @ObservedObject var store: Store
    var showNotchToggle = false
    private var screenPicker: some View {
        Picker("Écran", selection: $store.onPrimaryScreen) {
            Text("MacBook (encoche)").tag(false)
            Text("Écran principal").tag(true)
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "waveform.path").foregroundStyle(.secondary)
                Text("Orca Island").font(.headline)
                Text("\(store.agents.count) · \(store.pending) non lus").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                Button { store.showSettings() } label: { Image(systemName: "gearshape") }
                    .buttonStyle(.plain).accessibilityLabel("Réglages")
            }
            if showNotchToggle {
                Toggle("Afficher Orca Island sur l’écran", isOn: $store.notch)
                    .toggleStyle(.switch)
                screenPicker
            }
            Text(store.connection).font(.caption).foregroundStyle(store.demo ? .orange : .secondary)
            if let error = store.error { Text(error).font(.caption).foregroundStyle(.red) }
            else if let result = store.lastNavigation { Text(result).font(.caption).foregroundStyle(.green) }
            if store.agents.isEmpty {
                Text("Aucun agent détecté").foregroundStyle(.secondary).padding(.vertical, 20)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        let projects = Dictionary(grouping: store.agents, by: \.project)
                        ForEach(projects.keys.sorted(), id: \.self) { project in
                            let agents = projects[project] ?? []
                            DisclosureGroup(isExpanded: Binding(
                                get: { !store.collapsedProjects.contains(project) },
                                set: { expanded in
                                    if expanded { store.collapsedProjects.remove(project) }
                                    else { store.collapsedProjects.insert(project) }
                                }
                            )) {
                                VStack(alignment: .leading, spacing: 12) {
                                    ForEach(AgentState.allCases, id: \.self) { state in
                                        let rows = agents.filter { $0.state == state }
                                        if !rows.isEmpty {
                                            VStack(alignment: .leading, spacing: 8) {
                                                Text(state.rawValue.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(state.color)
                                                ForEach(rows) { agent in
                                                    Button { Task { await store.navigate(agent) } } label: {
                                                        HStack(spacing: 10) {
                                                            Image(systemName: state.icon).foregroundStyle(state.color).frame(width: 22)
                                                            VStack(alignment: .leading, spacing: 4) {
                                                                Text(agent.title).font(.subheadline.weight(.medium)).lineLimit(1)
                                                                Text(agent.workspace).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                                                if let detail = agent.detail {
                                                                    Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                                                                }
                                                            }
                                                            Spacer(minLength: 8)
                                                            if store.unread[agent.id] != nil { Circle().fill(state.color).frame(width: 6, height: 6) }
                                                            Text(agent.since, style: .relative).font(.caption2).foregroundStyle(.secondary)
                                                            Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary)
                                                        }
                                                        .padding(8).background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
                                                    }.buttonStyle(.plain).disabled(store.navigationInProgress).accessibilityHint("Ouvrir cette conversation dans Orca")
                                                }
                                            }
                                        }
                                    }
                                }.padding(.top, 8)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "folder.fill").foregroundStyle(.secondary)
                                    Text(project).font(.subheadline.weight(.semibold)).lineLimit(1)
                                    Text("\(agents.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                    Spacer()
                                    let needsYou = agents.filter { $0.state.needsPerson }.count
                                    if needsYou > 0 {
                                        Label("\(needsYou)", systemImage: "exclamationmark.bubble.fill")
                                            .foregroundStyle(AgentState.attention.color)
                                            .accessibilityLabel("\(needsYou) nécessitent une intervention")
                                    }
                                    let unread = agents.filter { store.unread[$0.id] != nil }.count
                                    if unread > 0 {
                                        Label("\(unread)", systemImage: "circle.fill")
                                            .foregroundStyle(.secondary)
                                            .accessibilityLabel("\(unread) non lus")
                                    }
                                }.font(.caption.monospacedDigit())
                            }
                        }
                    }
                }.frame(maxHeight: 400)
            }
            ForEach(Feed.allCases.filter { $0.inboxKind != nil }, id: \.self) { InboxSection(store: store, feed: $0) }
            Divider()
            HStack {
                Button("Actualiser") { Task { await store.refresh() } }.buttonStyle(.plain)
                Spacer()
                Button("Quitter") { NSApp.terminate(nil) }.buttonStyle(.plain)
            }.font(.caption).foregroundStyle(.secondary)
        }.padding(20).frame(width: 440).preferredColorScheme(.dark)
    }
}

/// Entries of one inbox feed (Slack drafts, PR reviews): a click opens it, the cross marks it handled.
struct InboxSection: View {
    @ObservedObject var store: Store
    let feed: Feed
    var body: some View {
        let items = store.items(feed)
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(feed.rawValue.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(AgentState.attention.color)
                ForEach(items) { item in
                    HStack(spacing: 10) {
                        Button { store.open(item) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                if feed != .slack { Text(item.title).font(.caption.weight(.semibold)).foregroundStyle(.secondary) }
                                Text(item.message).font(.subheadline.weight(.medium)).lineLimit(2)
                                Text(item.at).font(.caption2).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }.buttonStyle(.plain)
                        Button { store.dismiss(item) } label: { Image(systemName: "xmark") }
                            .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Marquer comme traité")
                    }.padding(8).background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }
    }
}

struct SettingsView: View {
    @ObservedObject var store: Store
    var body: some View {
        Form {
            Section("Intégration") {
                Text(store.connection)
                Toggle("Afficher Orca Island sur l’écran", isOn: $store.notch)
                Picker("Écran", selection: $store.onPrimaryScreen) {
                    Text("MacBook (encoche)").tag(false)
                    Text("Écran principal").tag(true)
                }
                Toggle("Mode démonstration (agents fictifs)", isOn: Binding(get: { store.demo }, set: { store.setDemo($0) }))
                Button("Actualiser") { Task { await store.refresh() } }
            }
            Section("Notifications") {
                Toggle("Notifications système", isOn: $store.notifications)
                Toggle("Fin de tâche", isOn: $store.notifyCompleted)
                Toggle("Attente de réponse", isOn: $store.notifyInput)
                Toggle("Demande de validation", isOn: $store.notifyApproval)
                Toggle("Erreur", isOn: $store.notifyError)
                Toggle("Mode silencieux", isOn: $store.silent)
                Button("Autoriser les notifications macOS") { store.requestNotifications() }
            }
        }.formStyle(.grouped).frame(width: 460, height: 460)
    }
}

@main struct OrcaIslandApp: App {
    @StateObject private var store = Store.shared
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene {
        MenuBarExtra {
            AgentList(store: store, showNotchToggle: true)
        } label: {
            Label("\(store.working) · \(store.attention) · \(store.pending)", systemImage: store.attention > 0 || store.pending > 0 ? "exclamationmark.bubble.fill" : "waveform.path")

        }.menuBarExtraStyle(.window)
        Settings { SettingsView(store: store) }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private var island: IslandPanel?
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        Store.shared.start()
        island = IslandPanel(store: Store.shared)
    }
}

@MainActor final class SettingsWindow {
    static let shared = SettingsWindow()
    private var window: NSWindow?
    func show(store: Store) {
        if window == nil {
            let controller = NSHostingController(rootView: SettingsView(store: store))
            let window = NSWindow(contentViewController: controller)
            window.title = "Réglages Orca Island"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
