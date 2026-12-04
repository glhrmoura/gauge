import Foundation

enum Strategy: String, CaseIterable, Identifiable, Codable {
    case mobile
    case desktop

    var id: String { rawValue }
    var title: String { self == .mobile ? "Mobile" : "Desktop" }
    var symbol: String { self == .mobile ? "iphone" : "desktopcomputer" }
}

struct PageSpeedResult: Decodable {
    let id: String
    let analysisUTCTimestamp: String
    let lighthouseResult: LighthouseResult
}

struct LighthouseResult: Decodable {
    let finalDisplayedUrl: String?
    let fetchTime: String?
    let lighthouseVersion: String?
    let categories: [String: LighthouseCategory]
    let audits: [String: LighthouseAudit]
}

struct LighthouseCategory: Decodable {
    let id: String
    let title: String
    let score: Double?
    let auditRefs: [AuditRef]
}

struct AuditRef: Decodable {
    let id: String
    let weight: Double
    let group: String?
}

struct LighthouseAudit: Decodable {
    let id: String
    let title: String
    let description: String?
    let score: Double?
    let scoreDisplayMode: String?
    let displayValue: String?
    let numericValue: Double?
    let details: AuditDetails?
}

struct AuditDetails: Decodable {
    let data: String?

    enum CodingKeys: String, CodingKey { case data }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        data = try? container.decode(String.self, forKey: .data)
    }
}

struct PageSpeedError: Decodable {
    struct Body: Decodable { let code: Int; let message: String }
    let error: Body
}

struct Report: Identifiable {
    let id = UUID()
    let strategy: Strategy
    let result: PageSpeedResult
    let raw: Data
    let duration: TimeInterval

    var lighthouse: LighthouseResult { result.lighthouseResult }

    static let categoryOrder = ["performance", "accessibility", "best-practices", "seo", "agentic-browsing"]
    static let metricOrder = [
        "first-contentful-paint",
        "largest-contentful-paint",
        "total-blocking-time",
        "cumulative-layout-shift",
        "speed-index",
    ]

    var categories: [LighthouseCategory] {
        Self.categoryOrder.compactMap { lighthouse.categories[$0] }
    }

    var metrics: [LighthouseAudit] {
        Self.metricOrder.compactMap { lighthouse.audits[$0] }
    }

    var screenshot: Data? {
        guard let value = lighthouse.audits["final-screenshot"]?.details?.data,
              let comma = value.firstIndex(of: ",") else { return nil }
        return Data(base64Encoded: String(value[value.index(after: comma)...]))
    }

    func issues(in category: LighthouseCategory) -> [LighthouseAudit] {
        category.auditRefs
            .filter { $0.group != "metrics" && $0.group != "hidden" }
            .compactMap { lighthouse.audits[$0.id] }
            .filter { audit in
                guard let score = audit.score else { return false }
                let mode = audit.scoreDisplayMode ?? "binary"
                return score < 0.9 && mode != "informative" && mode != "notApplicable" && mode != "manual"
            }
            .sorted { ($0.score ?? 0) < ($1.score ?? 0) }
    }

    func passed(in category: LighthouseCategory) -> Int {
        category.auditRefs.compactMap { lighthouse.audits[$0.id] }.filter { ($0.score ?? 0) >= 0.9 }.count
    }
}

struct Analysis: Identifiable {
    let id = UUID()
    let url: String
    let date: Date
    var reports: [Strategy: Report] = [:]
    var errors: [Strategy: String] = [:]
}
