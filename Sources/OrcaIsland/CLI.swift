import Foundation
import OrcaCore

enum OrcaError: LocalizedError {
    case missing, failed, timeout, incomplete, navigation
    var errorDescription: String? {
        switch self {
        case .missing: "CLI Orca introuvable"
        case .failed: "Orca inaccessible ou réponse invalide"
        case .timeout: "Orca ne répond pas"
        case .incomplete: "Inventaire Orca incomplet"
        case .navigation: "Conversation exacte non accessible"
        }
    }
}

enum CLI {
    static let path = "/Applications/Orca.app/Contents/Resources/bin/orca"
    static func call<T: Decodable & Sendable>(_ args: [String], as: T.Type) async throws -> T {
        try await Task.detached(priority: .utility) {
            guard FileManager.default.isExecutableFile(atPath: path) else { throw OrcaError.missing }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = args + ["--json", "--environment", "local"]
            process.environment = ["HOME": NSHomeDirectory(), "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            try process.run()
            let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 8, execute: timeout)
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            timeout.cancel()
            guard process.terminationStatus == 0,
                  let response = try? JSONDecoder().decode(Envelope<T>.self, from: data),
                  response.ok, let result = response.result else { throw OrcaError.failed }
            return result
        }.value
    }
}

/// For commands whose output we do not read.
struct Ignored: Decodable, Sendable {}
