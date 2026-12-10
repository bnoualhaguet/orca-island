import AppKit
import SwiftUI
import Combine
import OrcaCore

@MainActor final class IslandPanel: NSObject {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private let store: Store
    private var cancellable: AnyCancellable?
    private var observers: [NSObjectProtocol] = []
    private var expanded = false
    private var clickMonitor: Any?

    init(store: Store) {
        self.store = store
        super.init()
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        cancellable = store.$notch.combineLatest(store.$screenName).sink { [weak self] _ in
            Task { @MainActor in self?.layout() }
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.layout() }
        })
        // The panel never takes focus, so a click anywhere else only reaches us as a global event: fold the island.
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.expanded else { return }
                self.expanded = false
                self.layout()
            }
        }
        layout()
    }

    private func layout() {
        if !store.notch { expanded = false }
        let screens = NSScreen.screens
        let preferred = ScreenChoice.index(of: screens.map { ScreenInfo(name: $0.localizedName, hasNotch: $0.safeAreaInsets.top > 0) }, chosen: store.screenName).map { screens[$0] }
        guard store.notch, let screen = preferred else {
            panel.orderOut(nil)
            return
        }
        var notch: CGRect?
        if screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            notch = CGRect(x: left.maxX, y: screen.frame.maxY - screen.safeAreaInsets.top,
                           width: right.minX - left.maxX, height: screen.safeAreaInsets.top)
        }
        let geometry = IslandGeometry(screen: screen.frame, visible: screen.visibleFrame, notch: notch, expanded: expanded, chips: Feed.allCases.count)
        let view = IslandView(store: store, expanded: expanded, geometry: geometry) { [weak self] in
            guard let self else { return }
            self.expanded.toggle()
            self.layout()
        }
        let hosting = NSHostingView(rootView: view)
        hosting.safeAreaRegions = []
        panel.contentView = hosting
        panel.setFrame(geometry.frame, display: true)
        panel.orderFrontRegardless()
    }
}

private struct IslandView: View {
    @ObservedObject var store: Store
    let expanded: Bool
    let geometry: IslandGeometry
    let toggle: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: 0) {
                    HStack(spacing: 0) { ForEach(Feed.allCases, id: \.self) { chip($0) } }.frame(width: geometry.wing)
                    Spacer().frame(width: geometry.centerWidth)
                    indicators([.working, .completed, .idle, .unknown]).frame(width: geometry.wing)
                }
                .frame(height: geometry.headerHeight)
                .frame(maxWidth: .infinity)
                // Cover the display pixels exposed by the hardware notch’s rounded corners.
                .background(.black, in: .rect(bottomLeadingRadius: expanded ? 0 : 16,
                                              bottomTrailingRadius: expanded ? 0 : 16))
                .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(expanded ? "Replier Orca Island" : "Déployer Orca Island")
            if expanded {
                AgentList(store: store)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            if expanded {
                Color(red: 0.067, green: 0.067, blue: 0.067)
                    .clipShape(.rect(bottomLeadingRadius: 19, bottomTrailingRadius: 19))
            }
        }
        .preferredColorScheme(.dark)
    }
    /// One chip per category: what needs me there, so agents, Slack and GitHub stay apart in the bar.
    @ViewBuilder func chip(_ feed: Feed) -> some View {
        switch feed {
        case .agents: indicators([.needsInput, .needsApproval, .attention, .error], symbol: "bubble.left.fill")
        case .slack: inboxChip(.slack, symbol: "number")
        case .github: inboxChip(.github, symbol: "arrow.triangle.pull")
        }
    }
    func inboxChip(_ feed: Feed, symbol: String) -> some View {
        let count = store.items(feed).count
        return HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 13)).foregroundStyle(count > 0 ? AgentState.attention.color : .gray)
            Text("\(count)").font(.system(size: 15, weight: .semibold, design: .monospaced)).foregroundStyle(.white)
        }.frame(width: 60).accessibilityLabel("\(count) \(feed.rawValue)")
    }
    func indicators(_ states: [AgentState], symbol: String? = nil) -> some View {
        let matching = store.agents.filter { states.contains($0.state) }
        let priority: [AgentState] = [.needsApproval, .needsInput, .attention, .error, .completed, .working, .idle, .unknown]
        let color = priority.first(where: { state in matching.contains(where: { $0.state == state }) })?.color ?? .gray
        return HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.system(size: 13)).foregroundStyle(color) }
            else { Circle().fill(color).frame(width: 10, height: 10) }
            Text("\(matching.count)").font(.system(size: 15, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
            if matching.contains(where: { store.unread[$0.id] != nil }) {
                Circle().fill(.white).frame(width: 5, height: 5)
            }
        }.frame(width: symbol == nil ? nil : 60)
        .accessibilityLabel("\(matching.count) agents")
    }
}
