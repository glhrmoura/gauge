import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    var urlText = "http://localhost:3000"
    var strategy: Strategy = .mobile
    var history: [Analysis] = []
    var selectedID: Analysis.ID?
    var running: Set<Strategy> = []
    var serverError: String?
    var serverReady = false
    var livePorts: Set<Int> = []

    static let commonPorts = [3000, 5173, 4321, 8080]

    private let server = ServerController()
    private let client = PageSpeedClient()

    var selected: Analysis? {
        history.first { $0.id == selectedID }
    }

    var isRunning: Bool { !running.isEmpty }

    func boot() async {
        do {
            try await server.start()
            serverReady = true
            serverError = nil
        } catch {
            serverError = error.localizedDescription
        }
    }

    func scanPorts() async {
        var found: Set<Int> = []
        await withTaskGroup(of: Int?.self) { group in
            for port in Self.commonPorts {
                group.addTask {
                    var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/")!)
                    request.httpMethod = "HEAD"
                    request.timeoutInterval = 0.6
                    return (try? await URLSession.shared.data(for: request)) != nil ? port : nil
                }
            }
            for await port in group {
                if let port { found.insert(port) }
            }
        }
        livePorts = found
    }

    func shutdown() {
        server.stop()
    }

    func analyze() {
        guard let url = normalizedURL() else { return }
        urlText = url
        let analysis = Analysis(url: url, date: Date())
        history.insert(analysis, at: 0)
        selectedID = analysis.id
        Task { await run(analysisID: analysis.id, url: url) }
    }

    func rerun(_ analysis: Analysis) {
        urlText = analysis.url
        analyze()
    }

    func copyEndpoint() {
        guard let url = normalizedURL() ?? selected?.url else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(PageSpeedClient.endpoint(for: url, strategy: strategy).absoluteString, forType: .string)
    }

    func copyJSON(_ report: Report) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(String(decoding: report.raw, as: UTF8.self), forType: .string)
    }

    func exportJSON(_ report: Report) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "pagespeed-\(report.strategy.rawValue).json"
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        try? report.raw.write(to: destination)
    }

    private func run(analysisID: Analysis.ID, url: String) async {
        if !serverReady { await boot() }
        guard serverReady else { return }
        let order: [Strategy] = strategy == .mobile ? [.mobile, .desktop] : [.desktop, .mobile]
        running = Set(order)
        for item in order {
            do {
                let report = try await client.run(url: url, strategy: item)
                update(analysisID) { $0.reports[item] = report }
            } catch {
                update(analysisID) { $0.errors[item] = error.localizedDescription }
            }
            running.remove(item)
        }
    }

    private func update(_ id: Analysis.ID, _ change: (inout Analysis) -> Void) {
        guard let index = history.firstIndex(where: { $0.id == id }) else { return }
        change(&history[index])
    }

    private func normalizedURL() -> String? {
        var value = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        if !value.contains("://") {
            let local = value.hasPrefix("localhost") || value.hasPrefix("127.") || value.hasPrefix("[::1]")
            value = (local ? "http://" : "https://") + value
        }
        guard let parsed = URL(string: value), parsed.host != nil else { return nil }
        return parsed.absoluteString
    }
}
