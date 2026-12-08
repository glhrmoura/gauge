import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    var urlText = "http://localhost:3000"
    var strategy: Strategy = .mobile
    var profiles: Set<Profile> = [.pagespeed]
    var history: [Analysis] = []
    var selectedID: Analysis.ID?
    var busy = false
    var serverError: String?
    var serverReady = false
    var livePorts: Set<Int> = []

    static let commonPorts = [3000, 5173, 4321, 8080]

    private let server = ServerController()
    private let client = PageSpeedClient()

    var selected: Analysis? {
        history.first { $0.id == selectedID }
    }

    var isRunning: Bool { busy }

    var orderedProfiles: [Profile] { Profile.allCases.filter { profiles.contains($0) } }

    func toggle(_ profile: Profile) {
        if profiles.contains(profile) {
            if profiles.count > 1 { profiles.remove(profile) }
        } else {
            profiles.insert(profile)
        }
    }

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
        let date = Date()
        let queue = orderedProfiles.map { Analysis(url: url, date: date, profile: $0) }
        guard let first = queue.first else { return }
        history.insert(contentsOf: queue, at: 0)
        selectedID = first.id
        busy = true
        Task {
            for analysis in queue where history.contains(where: { $0.id == analysis.id }) {
                await run(analysisID: analysis.id, url: url, profile: analysis.profile)
            }
            busy = false
        }
    }

    func delete(_ analysis: Analysis) {
        guard let index = history.firstIndex(where: { $0.id == analysis.id }) else { return }
        history.remove(at: index)
        if selectedID == analysis.id {
            selectedID = history.indices.contains(index) ? history[index].id : history.last?.id
        }
    }

    func clearHistory() {
        history.removeAll()
        selectedID = nil
    }

    func rerun(_ analysis: Analysis) {
        urlText = analysis.url
        profiles = [analysis.profile]
        analyze()
    }

    func copyEndpoint() {
        guard let url = normalizedURL() ?? selected?.url else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(PageSpeedClient.endpoint(for: url, strategy: strategy, profile: selected?.profile ?? orderedProfiles.first ?? .pagespeed).absoluteString, forType: .string)
    }

    func copyJSON(_ report: Report) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(String(decoding: report.raw, as: UTF8.self), forType: .string)
    }

    func exportJSON(_ report: Report) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(selected?.profile.rawValue ?? "pagespeed")-\(report.strategy.rawValue).json"
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        try? report.raw.write(to: destination)
    }

    private func run(analysisID: Analysis.ID, url: String, profile: Profile) async {
        if !serverReady { await boot() }
        guard serverReady else { return }
        let order: [Strategy] = strategy == .mobile ? [.mobile, .desktop] : [.desktop, .mobile]
        update(analysisID) { $0.started = Date() }
        for item in order {
            do {
                let report = try await client.run(url: url, strategy: item, profile: profile)
                update(analysisID) { $0.reports[item] = report }
            } catch {
                update(analysisID) { $0.errors[item] = error.localizedDescription }
            }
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
