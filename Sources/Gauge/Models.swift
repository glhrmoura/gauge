import Foundation

enum Strategy: String, CaseIterable, Identifiable, Codable {
    case mobile
    case desktop

    var id: String { rawValue }
    var title: String { self == .mobile ? "Mobile" : "Desktop" }
    var symbol: String { self == .mobile ? "iphone" : "desktopcomputer" }
}

enum Profile: String, CaseIterable, Identifiable, Codable {
    case pagespeed
    case lighthouse

    var id: String { rawValue }
    var title: String { self == .pagespeed ? "PageSpeed" : "Lighthouse" }
    var detail: String {
        self == .pagespeed
            ? "Calibrated to the PageSpeed Insights servers"
            : "Stock Lighthouse, like Chrome DevTools"
    }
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
    let categoryGroups: [String: CategoryGroup]?
}

struct CategoryGroup: Decodable {
    let title: String
    let description: String?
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
    let type: String?
    let data: String?
    let headings: [AuditHeading]
    let items: [[String: JSONValue]]

    enum CodingKeys: String, CodingKey { case type, data, headings, items }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try? container.decode(String.self, forKey: .type)
        data = try? container.decode(String.self, forKey: .data)
        headings = (try? container.decode([AuditHeading].self, forKey: .headings)) ?? []
        items = (try? container.decode([[String: JSONValue]].self, forKey: .items)) ?? []
    }

    var isTable: Bool { (type == "table" || type == "opportunity") && !headings.isEmpty && !items.isEmpty }
}

struct AuditHeading: Decodable {
    let key: String?
    let label: String?
    let valueType: String?

    enum CodingKeys: String, CodingKey { case key, label, valueType, text, itemType }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        key = try? container.decode(String.self, forKey: .key)
        label = (try? container.decode(String.self, forKey: .label)) ?? (try? container.decode(String.self, forKey: .text))
        valueType = (try? container.decode(String.self, forKey: .valueType)) ?? (try? container.decode(String.self, forKey: .itemType))
    }
}

enum JSONValue: Decodable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([String: JSONValue].self) { self = .object(value) }
        else if let value = try? container.decode([JSONValue].self) { self = .array(value) }
        else { self = .null }
    }

    var string: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    var number: Double? {
        if case .number(let value) = self { return value }
        return nil
    }

    subscript(key: String) -> JSONValue? {
        if case .object(let value) = self { return value[key] }
        return nil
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
        sections(in: category).passed.count
    }

    func sections(in category: LighthouseCategory) -> AuditSections {
        var sections = AuditSections()
        let refs = category.auditRefs.filter { $0.group != "metrics" && $0.group != "hidden" }
        for ref in refs {
            guard let audit = lighthouse.audits[ref.id] else { continue }
            let entry = AuditEntry(audit: audit, group: ref.group.flatMap { lighthouse.categoryGroups?[$0]?.title })
            switch audit.scoreDisplayMode ?? "binary" {
            case "manual": sections.manual.append(entry)
            case "notApplicable": sections.notApplicable.append(entry)
            case "informative":
                if audit.details?.isTable == true || audit.displayValue != nil { sections.diagnostics.append(entry) }
            case "error": sections.failing.append(entry)
            default:
                if let score = audit.score, score < 0.9 { sections.failing.append(entry) } else if audit.score != nil { sections.passed.append(entry) }
            }
        }
        sections.failing.sort { ($0.audit.score ?? 0) < ($1.audit.score ?? 0) }
        return sections
    }
}

struct AuditEntry: Identifiable {
    let audit: LighthouseAudit
    let group: String?
    var id: String { audit.id }
}

struct AuditSections {
    var failing: [AuditEntry] = []
    var diagnostics: [AuditEntry] = []
    var manual: [AuditEntry] = []
    var passed: [AuditEntry] = []
    var notApplicable: [AuditEntry] = []
}

struct Analysis: Identifiable {
    let id = UUID()
    let url: String
    let date: Date
    let profile: Profile
    var batch = UUID()
    var started: Date?
    var reports: [Strategy: Report] = [:]
    var errors: [Strategy: String] = [:]

    static let stoppedMessage = "Stopped before it finished."

    func wasStopped(_ strategy: Strategy) -> Bool {
        errors[strategy] == Self.stoppedMessage
    }
}

struct RunGroup: Identifiable {
    let id: UUID
    var runs: [Analysis]

    var first: Analysis { runs[0] }

    static func grouping(_ history: [Analysis]) -> [RunGroup] {
        var groups: [RunGroup] = []
        for analysis in history {
            if let last = groups.indices.last, groups[last].id == analysis.batch {
                groups[last].runs.append(analysis)
            } else {
                groups.append(RunGroup(id: analysis.batch, runs: [analysis]))
            }
        }
        return groups
    }
}
