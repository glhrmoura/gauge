import Foundation

struct PageSpeedClient {
    static let categories = ["PERFORMANCE", "ACCESSIBILITY", "BEST_PRACTICES", "SEO", "AGENTIC_BROWSING"]

    private let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 600
        configuration.timeoutIntervalForResource = 600
        return URLSession(configuration: configuration)
    }()

    static func endpoint(for url: String, strategy: Strategy, profile: Profile) -> URL {
        var components = URLComponents(url: ServerController.baseURL.appendingPathComponent("pagespeedonline/v5/runPagespeed"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "url", value: url),
            URLQueryItem(name: "strategy", value: strategy.rawValue.uppercased()),
            URLQueryItem(name: "profile", value: profile.rawValue),
        ] + categories.map { URLQueryItem(name: "category", value: $0) }
        return components.url!
    }

    func run(url: String, strategy: Strategy, profile: Profile) async throws -> Report {
        let started = Date()
        let (data, response) = try await session.data(from: Self.endpoint(for: url, strategy: strategy, profile: profile))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            let message = (try? JSONDecoder().decode(PageSpeedError.self, from: data))?.error.message
            throw GaugeError.message(message ?? "Request failed with status \(status)")
        }
        let result = try JSONDecoder().decode(PageSpeedResult.self, from: data)
        return Report(strategy: strategy, result: result, raw: data, duration: Date().timeIntervalSince(started))
    }
}
