import SwiftUI

struct AnalysisView: View {
    @Environment(AppModel.self) private var model
    let analysis: Analysis
    @State private var tab: Strategy = .mobile

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                content
            }
            .padding(Theme.gutter)
            .frame(maxWidth: 1080)
            .frame(maxWidth: .infinity)
        }
        .onAppear { tab = model.strategy }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(analysis.url)
                    .font(Theme.display(26))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            DeviceToggle(selection: $tab)
        }
    }

    private var subtitle: String {
        var parts = [analysis.date.formatted(date: .abbreviated, time: .shortened)]
        if let report = analysis.reports[tab] {
            parts.append("Lighthouse \(report.lighthouse.lighthouseVersion ?? "")")
            parts.append(String(format: "%.1f s", report.duration))
        }
        return parts.joined(separator: "  ·  ")
    }

    @ViewBuilder
    private var content: some View {
        if let report = analysis.reports[tab] {
            ReportView(report: report)
                .id(report.id)
                .transition(.opacity)
        } else if let error = analysis.errors[tab] {
            Panel {
                HStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(Theme.poor)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(tab.title) run failed")
                            .font(.headline)
                        Text(error)
                            .font(.callout)
                            .foregroundStyle(Theme.muted)
                            .textSelection(.enabled)
                    }
                }
            }
        } else {
            RunningView(url: analysis.url, strategy: tab, started: analysis.date)
        }
    }
}

struct RunningView: View {
    let url: String
    let strategy: Strategy
    let started: Date
    @State private var spin = false

    var body: some View {
        Panel(padding: 48) {
            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .stroke(Theme.brand.opacity(0.15), lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: 0.28)
                        .stroke(Theme.brand, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(spin ? 360 : 0))
                        .animation(.linear(duration: 1.1).repeatForever(autoreverses: false), value: spin)
                    Image(systemName: strategy.symbol)
                        .font(.system(size: 26))
                        .foregroundStyle(Theme.muted)
                }
                .frame(width: 96, height: 96)
                Text("Running Lighthouse on \(strategy.title.lowercased())")
                    .font(Theme.display(20))
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text("\(Int(context.date.timeIntervalSince(started))) s elapsed. A run takes 10 to 40 s.")
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(Theme.muted)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .onAppear { spin = true }
    }
}

struct ReportView: View {
    @Environment(AppModel.self) private var model
    let report: Report
    @State private var categoryID = "performance"
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 8) {
                ForEach(report.categories, id: \.id) { category in
                    CategoryTab(category: category, selected: categoryID == category.id) {
                        withAnimation(.easeOut(duration: 0.2)) { categoryID = category.id }
                    }
                }
            }

            if categoryID == "performance" {
                PerformanceOverview(report: report)
            }

            if let category = report.lighthouse.categories[categoryID] {
                IssuesSection(report: report, category: category)
            }

            HStack(spacing: 8) {
                Spacer()
                Button {
                    model.copyJSON(report)
                    withAnimation(.easeOut(duration: 0.15)) { copied = true }
                    Task {
                        try? await Task.sleep(for: .seconds(1.6))
                        withAnimation(.easeOut(duration: 0.15)) { copied = false }
                    }
                } label: {
                    Label(copied ? "Copied" : "Copy JSON", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .foregroundStyle(copied ? Theme.brand : Theme.ink)
                }
                .buttonStyle(ChipButtonStyle())
                Button {
                    model.exportJSON(report)
                } label: {
                    Label("Export JSON", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(ChipButtonStyle())
            }
        }
    }
}

struct PerformanceOverview: View {
    let report: Report

    var body: some View {
        let performance = report.lighthouse.categories["performance"]
        HStack(alignment: .top, spacing: 16) {
            Panel(padding: 24) {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(alignment: .center, spacing: 22) {
                        Dial(score: performance?.score, size: 150, showsNeedle: true)
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Performance")
                                .font(Theme.display(28))
                            Text("Simulated throttling, same settings as PageSpeed Insights. Values vary a little between runs.")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.muted)
                                .fixedSize(horizontal: false, vertical: true)
                            Legend()
                        }
                    }
                    Divider()
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 24), GridItem(.flexible(), spacing: 24)], alignment: .leading, spacing: 22) {
                        ForEach(report.metrics, id: \.id) { metric in
                            MetricRow(metric: metric, strategy: report.strategy, weight: weight(of: metric.id))
                        }
                    }
                }
            }
            if let data = report.screenshot, let image = NSImage(data: data) {
                DeviceFrame(image: image, strategy: report.strategy)
            }
        }
    }

    private func weight(of id: String) -> Int {
        Int(report.lighthouse.categories["performance"]?.auditRefs.first { $0.id == id }?.weight ?? 0)
    }
}

struct Legend: View {
    var body: some View {
        HStack(spacing: 14) {
            item(0.2, "0–49")
            item(0.6, "50–89")
            item(1, "90–100")
        }
        .font(.system(size: 11).monospacedDigit())
        .foregroundStyle(Theme.muted)
    }

    private func item(_ score: Double, _ label: String) -> some View {
        HStack(spacing: 5) {
            ScoreShape(score: score, size: 8)
            Text(label)
        }
    }
}

struct MetricRow: View {
    let metric: LighthouseAudit
    let strategy: Strategy
    let weight: Int
    @State private var marker: Double = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ScoreShape(score: metric.score, size: 8)
                Text(MetricInfo.short(metric.id))
                    .font(.system(size: 11, weight: .bold))
                Text(metric.title)
                    .font(.system(size: 11))
                    .lineLimit(1)
                    .foregroundStyle(Theme.muted)
                Spacer()
                Text("\(weight)%")
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(Theme.faint)
            }
            Text(metric.displayValue ?? "–")
                .font(Theme.number(34, .bold))
                .foregroundStyle(Theme.color(for: metric.score))
            if let scale = MetricScale.scale(for: metric.id, strategy: strategy), let value = metric.numericValue {
                ThresholdBar(scale: scale, marker: marker)
                    .onAppear {
                        withAnimation(.easeOut(duration: 0.8).delay(0.15)) { marker = scale.position(of: value) }
                    }
            }
        }
    }
}

struct ThresholdBar: View {
    let scale: MetricScale
    let marker: Double

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let good = scale.good / scale.max
            let poor = scale.poor / scale.max
            ZStack(alignment: .leading) {
                HStack(spacing: 2) {
                    Capsule().fill(Theme.good.opacity(0.55)).frame(width: width * good - 2)
                    Capsule().fill(Theme.average.opacity(0.55)).frame(width: width * (poor - good) - 2)
                    Capsule().fill(Theme.poor.opacity(0.55))
                }
                .frame(height: 4)
                Circle()
                    .fill(Theme.ink)
                    .frame(width: 10, height: 10)
                    .overlay(Circle().strokeBorder(Theme.panel, lineWidth: 2))
                    .offset(x: max(0, min(width - 10, width * marker - 5)))
            }
            .frame(height: 10)
        }
        .frame(height: 10)
    }
}

struct DeviceFrame: View {
    let image: NSImage
    let strategy: Strategy

    var body: some View {
        let mobile = strategy == .mobile
        VStack(spacing: 0) {
            if !mobile {
                HStack(spacing: 5) {
                    ForEach(0..<3, id: \.self) { _ in
                        Circle().fill(Color.white.opacity(0.18)).frame(width: 7, height: 7)
                    }
                    Spacer()
                }
                .padding(.horizontal, 10)
                .frame(height: 22)
            }
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: mobile ? 16 : 4, style: .continuous))
        }
        .padding(mobile ? 8 : 6)
        .padding(.top, mobile ? 0 : -6)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: mobile ? 24 : Theme.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: mobile ? 24 : Theme.radius, style: .continuous).strokeBorder(Theme.line))
        .frame(width: mobile ? 200 : 340)
        .frame(maxHeight: 420)
        .hoverLift()
    }
}

struct IssuesSection: View {
    let report: Report
    let category: LighthouseCategory

    var body: some View {
        let issues = report.issues(in: category)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(issues.isEmpty ? "\(category.title): nothing to fix" : "\(category.title): \(issues.count) to fix")
                    .font(Theme.display(20))
                Spacer()
                Label("\(report.passed(in: category)) passed", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.good)
            }
            if !issues.isEmpty {
                VStack(spacing: 8) {
                    ForEach(issues, id: \.id) { audit in
                        IssueRow(audit: audit)
                    }
                }
            }
        }
    }
}

struct IssueRow: View {
    let audit: LighthouseAudit
    @State private var expanded = false
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                HStack(spacing: 10) {
                    ScoreShape(score: audit.score)
                    Text(audit.title)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                    if let value = audit.displayValue {
                        Text(value)
                            .font(.system(size: 12, weight: .medium).monospacedDigit())
                            .foregroundStyle(Theme.color(for: audit.score))
                    }
                    Spacer(minLength: 12)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.faint)
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
                .pointer()

            if expanded {
                VStack(alignment: .leading, spacing: 8) {
                    Text(markdown(audit.description ?? ""))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.muted)
                        .textSelection(.enabled)
                    Text(audit.id)
                        .font(Theme.mono(11))
                        .foregroundStyle(Theme.faint)
                        .textSelection(.enabled)
                }
                .padding(.horizontal, 35)
                .padding(.bottom, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Theme.panel.opacity(hovering || expanded ? 1 : 0.7), in: RoundedRectangle(cornerRadius: Theme.radiusSmall + 2, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusSmall + 2, style: .continuous).strokeBorder(Theme.line))
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
    }

    private func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text)) ?? AttributedString(text)
    }
}
