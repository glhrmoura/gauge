import SwiftUI

struct AuditsSection: View {
    let report: Report
    let category: LighthouseCategory

    var body: some View {
        let sections = report.sections(in: category)
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                Text(sections.failing.isEmpty ? "\(category.title): nothing to fix" : "\(category.title): \(sections.failing.count) to fix")
                    .font(Theme.display(20))
                Spacer()
                Label("\(sections.passed.count) passed", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.good)
            }
            if !sections.failing.isEmpty {
                GroupedAudits(entries: sections.failing)
            }
            AuditGroup(title: "Diagnostics", note: "More information about how the page loads. These do not change the score.", entries: sections.diagnostics, startsOpen: sections.failing.isEmpty)
            AuditGroup(title: "Check manually", note: "Lighthouse cannot test these; review them by hand.", entries: sections.manual)
            AuditGroup(title: "Passed audits", entries: sections.passed)
            AuditGroup(title: "Not applicable", entries: sections.notApplicable)
        }
    }
}

struct GroupedAudits: View {
    let entries: [AuditEntry]

    var body: some View {
        let groups = Dictionary(grouping: entries) { $0.group ?? "" }
        let order = entries.reduce(into: [String]()) { list, entry in
            let key = entry.group ?? ""
            if !list.contains(key) { list.append(key) }
        }
        VStack(alignment: .leading, spacing: 14) {
            ForEach(order, id: \.self) { key in
                VStack(alignment: .leading, spacing: 8) {
                    if !key.isEmpty {
                        Eyebrow(text: key)
                    }
                    ForEach(groups[key] ?? []) { entry in
                        AuditRow(audit: entry.audit)
                    }
                }
            }
        }
    }
}

struct AuditGroup: View {
    let title: String
    var note: String? = nil
    let entries: [AuditEntry]
    var startsOpen = false
    @State private var open: Bool?
    @State private var hovering = false

    var body: some View {
        if !entries.isEmpty {
            let isOpen = open ?? startsOpen
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { open = !isOpen }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.faint)
                            .rotationEffect(.degrees(isOpen ? 90 : 0))
                        Text(title)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.ink.opacity(hovering ? 1 : 0.9))
                        Text("\(entries.count)")
                            .font(Theme.mono(11, .semibold))
                            .foregroundStyle(Theme.faint)
                        Spacer()
                    }
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointer()
                .onHover { hovering = $0 }

                if isOpen {
                    if let note {
                        Text(note)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.muted)
                    }
                    GroupedAudits(entries: entries)
                }
            }
            .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1).offset(y: -9) }
        }
    }
}

struct AuditRow: View {
    let audit: LighthouseAudit
    @State private var expanded = false
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                HStack(spacing: 10) {
                    marker
                    Text(audit.title)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                    if let value = audit.displayValue {
                        Text(value)
                            .font(.system(size: 12, weight: .medium).monospacedDigit())
                            .foregroundStyle(scored ? Theme.color(for: audit.score) : Theme.muted)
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
                VStack(alignment: .leading, spacing: 12) {
                    Text(markdown(audit.description ?? ""))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.muted)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    if let details = audit.details, details.isTable {
                        DetailsTable(details: details)
                    }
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

    private var scored: Bool {
        !["informative", "manual", "notApplicable"].contains(audit.scoreDisplayMode ?? "binary")
    }

    @ViewBuilder
    private var marker: some View {
        if scored {
            ScoreShape(score: audit.score)
        } else {
            Circle()
                .strokeBorder(Theme.faint, lineWidth: 1.5)
                .frame(width: 9, height: 9)
        }
    }

    private func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text)) ?? AttributedString(text)
    }
}

struct DetailsTable: View {
    let details: AuditDetails
    private let limit = 15

    var body: some View {
        let headings = details.headings.filter { $0.key != nil }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                ForEach(Array(headings.enumerated()), id: \.offset) { index, heading in
                    Text(heading.label ?? "")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.faint)
                        .frame(maxWidth: index == 0 ? .infinity : 110, alignment: index == 0 ? .leading : .trailing)
                }
            }
            .padding(.vertical, 8)
            ForEach(Array(details.items.prefix(limit).enumerated()), id: \.offset) { _, item in
                HStack(alignment: .top, spacing: 12) {
                    ForEach(Array(headings.enumerated()), id: \.offset) { index, heading in
                        Text(format(item[heading.key ?? ""], type: heading.valueType))
                            .font(index == 0 ? Theme.mono(11) : .system(size: 11).monospacedDigit())
                            .foregroundStyle(index == 0 ? Theme.ink.opacity(0.9) : Theme.muted)
                            .lineLimit(index == 0 ? 3 : 1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                            .frame(maxWidth: index == 0 ? .infinity : 110, alignment: index == 0 ? .leading : .trailing)
                    }
                }
                .padding(.vertical, 7)
                .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
            }
            if details.items.count > limit {
                Text("\(details.items.count - limit) more in the JSON report")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.faint)
                    .padding(.top, 8)
            }
        }
    }

    private func format(_ value: JSONValue?, type: String?) -> String {
        guard let value else { return "" }
        switch value {
        case .number(let number):
            switch type {
            case "bytes": return String(format: "%.1f KiB", number / 1024)
            case "ms", "timespanMs": return String(format: "%.0f ms", number)
            case "numeric": return number.rounded() == number ? String(Int(number)) : String(format: "%.3f", number)
            default: return number.rounded() == number ? String(Int(number)) : String(format: "%.2f", number)
            }
        case .string(let text):
            return text
        case .bool(let flag):
            return flag ? "Yes" : "No"
        case .object:
            let kind = value["type"]?.string
            if kind == "node" {
                return value["nodeLabel"]?.string ?? value["snippet"]?.string ?? value["selector"]?.string ?? "Element"
            }
            if kind == "source-location" {
                let url = value["url"]?.string ?? ""
                let line = value["line"]?.number.map { ":\(Int($0) + 1)" } ?? ""
                return url + line
            }
            if kind == "link" { return value["text"]?.string ?? value["url"]?.string ?? "" }
            return value["value"]?.string ?? value["text"]?.string ?? value["url"]?.string ?? value["value"]?.number.map { String(format: "%.0f", $0) } ?? ""
        case .array(let list):
            return list.compactMap { $0.string }.joined(separator: ", ")
        case .null:
            return ""
        }
    }
}
