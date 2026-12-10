import Foundation
import CoreGraphics
import OrcaCore

@main struct CoreTests {
    static func main() throws {
        try CoreTests().testEvidence()
        try CoreTests().testNavigation()
        CoreTests().testIslandGeometry()
        if CommandLine.arguments.contains("--inventory") {
            let data = FileHandle.standardInput.readDataToEndOfFile()
            guard let inventory = try JSONDecoder().decode(Envelope<Inventory>.self, from: data).result else { fatalError("No inventory") }
            precondition(!inventory.truncated)
            print("Live local Codex agents decoded: \(inventory.agents.count)")
        }
        print("Core checks passed")
    }
    func row(_ state: String, extra: String = "") throws -> Row {
        try JSONDecoder().decode(Row.self, from: Data("""
        {"paneKey":"tab:leaf","state":"\(state)","stateStartedAt":1000\(extra)}
        """.utf8))
    }
    func testEvidence() throws {
        checkEqual(try row("working").classification, .working)
        checkEqual(try row("done").classification, .unknown)
        checkEqual(try row("done", extra: ",\"mainAgent\":{\"outcome\":\"success\"}").classification, .completed)
        checkEqual(try row("done", extra: ",\"mainAgent\":{\"outcome\":\"failure\"}").classification, .error)
        checkEqual(try row("waiting").classification, .attention)
        checkEqual(try row("waiting", extra: ",\"programStatus\":{\"state\":\"blocked\",\"kind\":\"permission\"}").classification, .needsApproval)
        checkEqual(try row("blocked", extra: ",\"programStatus\":{\"state\":\"blocked\",\"kind\":\"question\"}").classification, .needsInput)
        checkEqual(try row("working", extra: ",\"activity\":{\"status\":\"unverifiable\"}").classification, .unknown)
    }
    func testIslandGeometry() {
        let external = CGRect(x: 0, y: 0, width: 3440, height: 1440)
        let visible = CGRect(x: 0, y: 0, width: 3440, height: 1415)
        let floating = IslandGeometry(screen: external, visible: visible, notch: nil, expanded: false)
        checkEqual(floating.frame.midX, 1720)
        checkEqual(floating.frame.maxY, external.maxY)
        checkEqual(floating.frame.height, 32)
        let expanded = IslandGeometry(screen: external, visible: visible, notch: nil, expanded: true)
        checkEqual(expanded.frame.maxY, external.maxY)
        let laptop = CGRect(x: -1470, y: -739, width: 1470, height: 956)
        let notch = CGRect(x: -824, y: 185, width: 179, height: 32)
        let attached = IslandGeometry(screen: laptop, visible: laptop, notch: notch, expanded: false)
        checkEqual(attached.frame.midX, notch.midX)
        checkEqual(attached.frame.maxY, laptop.maxY)
        checkEqual(attached.frame.width, 351)
    }
    func testNavigation() throws {
        let agent = Agent(session: "session", pane: "tab:leaf", workspaceID: "workspace", title: "A", project: "P", workspace: "W", state: .working, since: Date())
        let places = try JSONDecoder().decode(Places.self, from: Data("""
        {"places":[{"orcaSessionId":"session","paneKey":"tab:leaf","worktreeId":"workspace","kind":"terminal","hostId":"local"}]}
        """.utf8))
        let terms = try JSONDecoder().decode(Terminals.self, from: Data("""
        {"truncated":false,"terminals":[{"handle":"wrong","tabId":"tab","leafId":"other","worktreeId":"workspace","connected":true,"executionHostId":"local"},{"handle":"right","tabId":"tab","leafId":"leaf","worktreeId":"workspace","connected":true,"executionHostId":"local"}]}
        """.utf8))
        guard let terminal = Navigation.terminal(for: agent, places: places, terminals: terms) else { fatalError("No terminal") }
        checkEqual(terminal.handle, "right")
        let focus = try JSONDecoder().decode(Focus.self, from: Data("""
        {"handle":"right","tabId":"tab","worktreeId":"workspace","navigated":false}
        """.utf8))
        precondition(!Navigation.confirms(focus, terminal: terminal))
    }
}

func checkEqual<T: Equatable>(_ a: T, _ b: T) { precondition(a == b, "\(a) != \(b)") }
