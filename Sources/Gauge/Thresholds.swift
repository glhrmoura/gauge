import Foundation

struct MetricScale {
    let good: Double
    let poor: Double
    let max: Double

    static func scale(for id: String, strategy: Strategy) -> MetricScale? {
        let mobile = strategy == .mobile
        switch id {
        case "first-contentful-paint":
            return mobile ? MetricScale(good: 1800, poor: 3000, max: 4500) : MetricScale(good: 934, poor: 1600, max: 2400)
        case "largest-contentful-paint":
            return mobile ? MetricScale(good: 2500, poor: 4000, max: 6000) : MetricScale(good: 1200, poor: 2400, max: 3600)
        case "total-blocking-time":
            return mobile ? MetricScale(good: 200, poor: 600, max: 900) : MetricScale(good: 150, poor: 350, max: 525)
        case "cumulative-layout-shift":
            return MetricScale(good: 0.1, poor: 0.25, max: 0.4)
        case "speed-index":
            return mobile ? MetricScale(good: 3387, poor: 5800, max: 8700) : MetricScale(good: 1311, poor: 2300, max: 3450)
        default:
            return nil
        }
    }

    func position(of value: Double) -> Double {
        min(1, Swift.max(0, value / max))
    }
}

enum MetricInfo {
    static func short(_ id: String) -> String {
        switch id {
        case "first-contentful-paint": return "FCP"
        case "largest-contentful-paint": return "LCP"
        case "total-blocking-time": return "TBT"
        case "cumulative-layout-shift": return "CLS"
        case "speed-index": return "SI"
        default: return id
        }
    }

}
