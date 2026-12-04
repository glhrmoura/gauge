import Foundation

@MainActor
final class ServerController {
    nonisolated static let port = 9417
    nonisolated static let baseURL = URL(string: "http://127.0.0.1:\(port)")!

    private var process: Process?

    func start() async throws {
        if await isHealthy() { return }
        guard let script = Bundle.main.resourceURL?.appendingPathComponent("server/src/server.mjs"),
              FileManager.default.fileExists(atPath: script.path) else {
            throw GaugeError.message("Bundled server not found. Run `make app` to rebuild Gauge.")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-lc", "exec node \"\(script.path)\""]
        var environment = ProcessInfo.processInfo.environment
        environment["PORT"] = String(Self.port)
        process.environment = environment
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        self.process = process
        for _ in 0..<50 {
            try await Task.sleep(for: .milliseconds(200))
            if await isHealthy() { return }
        }
        throw GaugeError.message("The local Lighthouse server did not start. Make sure Node.js is installed and on your shell PATH.")
    }

    func stop() {
        process?.terminate()
        process = nil
    }

    private func isHealthy() async -> Bool {
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("health"))
        request.timeoutInterval = 1
        guard let (_, response) = try? await URLSession.shared.data(for: request) else { return false }
        return (response as? HTTPURLResponse)?.statusCode == 200
    }
}

enum GaugeError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        if case .message(let text) = self { return text }
        return nil
    }
}
