import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            Rail()
                .frame(width: 288)
            Rectangle()
                .fill(Theme.line)
                .frame(width: 1)
                .ignoresSafeArea()
            VStack(spacing: 0) {
                CommandBar()
                Group {
                    if let error = model.serverError {
                        ServerErrorView(message: error)
                    } else if let analysis = model.selected {
                        AnalysisView(analysis: analysis)
                            .id(analysis.id)
                            .transition(.opacity.combined(with: .offset(y: 8)))
                    } else {
                        EmptyStateView()
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .ignoresSafeArea(edges: .top)
        .background(Backdrop())
        .foregroundStyle(Theme.ink)
        .tint(Theme.brand)
        .animation(.easeOut(duration: 0.25), value: model.selectedID)
    }
}

struct Rail: View {
    @Environment(AppModel.self) private var model
    @State private var confirmingClear = false
    @State private var expanded: Set<UUID> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Dial(score: 0.72, size: 30, showsNeedle: true, showsNumber: false, color: Theme.brand)
                Text("Gauge")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
            }
            .padding(.horizontal, 20)
            .padding(.top, 50)
            .padding(.bottom, 26)

            HStack {
                Eyebrow(text: "Runs")
                if !model.history.isEmpty {
                    Text("\(model.history.count)")
                        .font(Theme.mono(10, .semibold))
                        .foregroundStyle(Theme.faint)
                }
                Spacer()
                if !model.history.isEmpty {
                    Button("Clear all") { confirmingClear = true }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .pointer()
                        .help("Delete every run")
                        .confirmationDialog("Delete all \(model.history.count) runs?", isPresented: $confirmingClear) {
                            Button("Delete All", role: .destructive) { model.clearHistory() }
                        } message: {
                            Text("The reports saved on disk by the API and MCP are kept.")
                        }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)

            if model.history.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("No runs yet.")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                    Text("Every page you test lands here with its mobile and desktop scores.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.muted)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: Theme.radiusSmall + 4, style: .continuous))
                .padding(.horizontal, 14)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(model.groups) { group in
                            if group.runs.count == 1 {
                                let analysis = group.first
                                RunCard(analysis: analysis, selected: model.selectedID == analysis.id) {
                                    model.selectedID = analysis.id
                                } onDelete: {
                                    withAnimation(.easeOut(duration: 0.2)) { model.delete(analysis) }
                                }
                                .contextMenu {
                                    Button("Run Again") { model.rerun(analysis) }
                                    Divider()
                                    Button("Delete Run", role: .destructive) { model.delete(analysis) }
                                }
                            } else {
                                RunGroupCard(group: group, expanded: expandedBinding(group.id))
                                    .contextMenu {
                                        Button("Run Again") { model.rerun(group) }
                                        Divider()
                                        Button("Delete Runs", role: .destructive) { model.delete(group) }
                                    }
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                }
                .scrollIndicators(.never)
            }

            HStack(spacing: 8) {
                Circle()
                    .fill(model.serverReady ? Theme.brand : Theme.poor)
                    .frame(width: 7, height: 7)
                Text(model.serverReady ? "127.0.0.1:\(String(ServerController.port))" : "Server offline")
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.muted)
                Spacer()
                Button {
                    model.copyEndpoint()
                } label: {
                    Image(systemName: "link")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.white.opacity(0.06)))
                }
                .buttonStyle(.plain)
                .pointer()
                .help("Copy the PageSpeed API URL for the current page")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
        }
        .background(Theme.rail.opacity(0.85))
        .onChange(of: model.selectedID, initial: true) { _, id in
            guard let batch = model.group(of: id) else { return }
            withAnimation(.easeOut(duration: 0.2)) { _ = expanded.insert(batch) }
        }
    }

    private func expandedBinding(_ id: UUID) -> Binding<Bool> {
        Binding {
            expanded.contains(id)
        } set: { open in
            withAnimation(.easeOut(duration: 0.2)) {
                if open { expanded.insert(id) } else { expanded.remove(id) }
            }
        }
    }
}

extension Analysis {
    var host: String {
        guard let url = URL(string: url), let host = url.host() else { return url }
        return url.port.map { "\(host):\($0)" } ?? host
    }

    var path: String {
        guard let value = URL(string: url)?.path(), !value.isEmpty else { return "/" }
        return value
    }
}

struct RunGroupCard: View {
    @Environment(AppModel.self) private var model
    let group: RunGroup
    @Binding var expanded: Bool
    @State private var hovering = false

    private var containsSelection: Bool {
        group.runs.contains { $0.id == model.selectedID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if expanded {
                VStack(spacing: 4) {
                    ForEach(group.runs) { analysis in
                        GroupRunRow(analysis: analysis, selected: model.selectedID == analysis.id) {
                            model.selectedID = analysis.id
                        }
                        .contextMenu {
                            Button("Run Again") { model.rerun(analysis) }
                            Divider()
                            Button("Delete Run", role: .destructive) { model.delete(analysis) }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(
            RoundedRectangle(cornerRadius: Theme.radiusSmall + 4, style: .continuous)
                .fill(containsSelection || expanded ? Theme.panel.opacity(containsSelection ? 1 : 0.6) : (hovering ? Theme.panel.opacity(0.5) : .clear))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radiusSmall + 4, style: .continuous)
                .strokeBorder(containsSelection ? Theme.line : .clear)
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSmall + 4, style: .continuous))
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .animation(.easeOut(duration: 0.15), value: containsSelection)
    }

    private var header: some View {
        Button {
            if expanded {
                expanded = false
            } else {
                expanded = true
                if !containsSelection { model.selectedID = group.first.id }
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center) {
                    Text(group.first.host)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(group.first.date, style: .time)
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(Theme.faint)
                        .opacity(hovering ? 0 : 1)
                        .overlay(alignment: .trailing) {
                            if hovering {
                                Button {
                                    withAnimation(.easeOut(duration: 0.2)) { model.delete(group) }
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(Theme.muted)
                                        .frame(width: 22, height: 22)
                                        .background(Circle().fill(Color.white.opacity(0.08)))
                                }
                                .buttonStyle(.plain)
                                .pointer()
                                .help("Delete these runs")
                                .transition(.opacity)
                            }
                        }
                }
                HStack(alignment: .center) {
                    Text(group.first.path)
                        .font(Theme.mono(11))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 8)
                    Text("\(group.runs.count) profiles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.faint)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.muted)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                }
                if !expanded {
                    HStack(spacing: 10) {
                        ForEach(group.runs) { analysis in
                            GroupSummary(analysis: analysis)
                        }
                    }
                    .padding(.top, 8)
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointer()
        .help(expanded ? "Collapse" : "Show each profile")
    }
}

struct GroupSummary: View {
    let analysis: Analysis

    var body: some View {
        HStack(spacing: 6) {
            Text(analysis.profile == .pagespeed ? "PS" : "LH")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Theme.faint)
            ForEach(Strategy.allCases) { strategy in
                let score = analysis.reports[strategy]?.lighthouse.categories["performance"]?.score
                HStack(spacing: 4) {
                    ScoreShape(score: score, size: 6)
                    Text(score.map { "\(Int(($0 * 100).rounded()))" } ?? "–")
                        .font(Theme.number(12, .bold))
                        .foregroundStyle(score == nil ? Theme.faint : Theme.ink)
                }
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 24)
        .background(Capsule().fill(Color.white.opacity(0.06)))
    }
}

struct GroupRunRow: View {
    let analysis: Analysis
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Text(analysis.profile.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(selected ? Theme.ink : Theme.muted)
                HStack(spacing: 8) {
                    ForEach(Strategy.allCases) { strategy in
                        ScoreChip(strategy: strategy, analysis: analysis)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous)
                    .fill(selected ? Color.white.opacity(0.07) : (hovering ? Color.white.opacity(0.04) : .clear))
            )
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(Theme.brand)
                    .frame(width: 3, height: 18)
                    .opacity(selected ? 1 : 0)
                    .offset(x: -1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointer()
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: selected)
        .animation(.easeOut(duration: 0.15), value: hovering)
    }
}

struct RunCard: View {
    let analysis: Analysis
    let selected: Bool
    let action: () -> Void
    let onDelete: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .center) {
                        Text(host)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text(analysis.date, style: .time)
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(Theme.faint)
                            .opacity(hovering ? 0 : 1)
                            .overlay(alignment: .trailing) {
                                if hovering {
                                    Button(action: onDelete) {
                                        Image(systemName: "trash")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(Theme.muted)
                                            .frame(width: 22, height: 22)
                                            .background(Circle().fill(Color.white.opacity(0.08)))
                                    }
                                    .buttonStyle(.plain)
                                    .pointer()
                                    .help("Delete this run")
                                    .transition(.opacity)
                                }
                            }
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Text(path)
                            .font(Theme.mono(11))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 8)
                        Text(analysis.profile.title)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.faint)
                    }
                }
                HStack(spacing: 8) {
                    ForEach(Strategy.allCases) { strategy in
                        ScoreChip(strategy: strategy, analysis: analysis)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.radiusSmall + 4, style: .continuous)
                    .fill(selected ? Theme.panel : (hovering ? Theme.panel.opacity(0.5) : .clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radiusSmall + 4, style: .continuous)
                    .strokeBorder(selected ? Theme.line : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
                .pointer()
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: selected)
        .animation(.easeOut(duration: 0.15), value: hovering)
    }

    private var host: String { analysis.host }
    private var path: String { analysis.path }
}

struct ScoreChip: View {
    let strategy: Strategy
    let analysis: Analysis

    var body: some View {
        let score = analysis.reports[strategy]?.lighthouse.categories["performance"]?.score
        let failed = analysis.errors[strategy] != nil
        HStack(spacing: 6) {
            Image(systemName: strategy.symbol)
                .font(.system(size: 11))
                .foregroundStyle(Theme.muted)
            if let score {
                ScoreShape(score: score, size: 7)
                Text("\(Int((score * 100).rounded()))")
                    .font(Theme.number(13, .bold))
                    .foregroundStyle(Theme.ink)
            } else if analysis.wasStopped(strategy) {
                Text("Stopped")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            } else if failed {
                Text("Failed")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.poor)
            } else {
                ProgressView().controlSize(.mini)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(Capsule().fill(Color.white.opacity(0.06)))
    }
}

struct CommandBar: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "globe")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(focused ? Theme.brand : Theme.faint)
                TextField("", text: $model.urlText, prompt: Text("localhost:3000 or any URL").foregroundStyle(Theme.faint))
                    .textFieldStyle(.plain)
                    .font(Theme.mono(15))
                    .focused($focused)
                    .onSubmit { model.analyze() }
            }
            .padding(.horizontal, 16)
            .frame(height: 48)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(focused ? Theme.brand.opacity(0.65) : Theme.line, lineWidth: focused ? 1.5 : 1)
            )
            .animation(.easeOut(duration: 0.15), value: focused)

            ProfileToggle()

            DeviceToggle(selection: $model.strategy, compact: true)

            if model.isRunning {
                Button {
                    model.stop()
                } label: {
                    HStack(spacing: 8) {
                        Text("Stop")
                        Image(systemName: "stop.fill")
                            .font(.system(size: 11, weight: .bold))
                    }
                }
                .buttonStyle(PrimaryButtonStyle(tint: Theme.poorDeep))
                .keyboardShortcut(".", modifiers: .command)
                .help("Stop the run (⌘.)")
            } else {
                Button {
                    model.analyze()
                } label: {
                    HStack(spacing: 8) {
                        Text("Analyze")
                        Image(systemName: "play.fill")
                            .font(.system(size: 12, weight: .bold))
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.top, 41)
        .padding(.bottom, 18)
    }
}

struct EmptyStateView: View {
    @Environment(AppModel.self) private var model
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 30) {
            Dial(score: appeared ? 0.94 : 0, size: 210, showsNeedle: true, showsNumber: false, color: Theme.brand)
            VStack(spacing: 12) {
                Text("Test any page your Mac can open.")
                    .font(Theme.display(34))
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                Text("PageSpeed mode reproduces the scores pagespeed.web.dev would give. Lighthouse mode runs stock Lighthouse, like Chrome DevTools.")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }
            VStack(spacing: 12) {
                Eyebrow(text: "Or test a port on this Mac")
                HStack(spacing: 8) {
                    ForEach(AppModel.commonPorts, id: \.self) { port in
                        let live = model.livePorts.contains(port)
                        Button {
                            model.urlText = "localhost:\(port)"
                            model.analyze()
                        } label: {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(live ? Theme.brand : Color.white.opacity(0.18))
                                    .frame(width: 6, height: 6)
                                Text(":\(String(port))")
                            }
                        }
                        .buttonStyle(ChipButtonStyle(active: live))
                        .help(live ? "Something is running on port \(port)" : "Nothing answers on port \(port) yet")
                    }
                }
            }
        }
        .padding(Theme.gutter)
        .padding(.bottom, 40)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 14)
        .onAppear {
            withAnimation(.easeOut(duration: 0.6)) { appeared = true }
        }
        .task {
            while !Task.isCancelled {
                await model.scanPorts()
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }
}

struct ServerErrorView: View {
    @Environment(AppModel.self) private var model
    let message: String

    var body: some View {
        VStack(spacing: 18) {
            Dial(score: 0.1, size: 140, showsNeedle: true, showsNumber: false, color: Theme.poor)
            Text("The Lighthouse server is not running.")
                .font(Theme.display(24))
            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Button("Start Server") { Task { await model.boot() } }
                .buttonStyle(PrimaryButtonStyle())
        }
    }
}
