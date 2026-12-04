import SwiftUI

struct Dial: View {
    let score: Double?
    let size: CGFloat
    var showsNeedle = false
    var showsNumber = true
    var color: Color? = nil
    @State private var progress: Double = 0

    private let sweep = 0.75

    var body: some View {
        let tint = color ?? Theme.color(for: score)
        let width = max(5, size * 0.07)
        ZStack {
            ForEach(0..<41, id: \.self) { index in
                let major = index % 10 == 0
                Capsule()
                    .fill(Double(index) / 40 <= progress ? tint.opacity(major ? 0.9 : 0.45) : Color.white.opacity(major ? 0.22 : 0.08))
                    .frame(width: major ? 2 : 1, height: size * (major ? 0.06 : 0.035))
                    .offset(y: -size * 0.355)
                    .rotationEffect(.degrees(-135 + 270 * Double(index) / 40))
            }
            Circle()
                .trim(from: 0, to: sweep)
                .stroke(Color.white.opacity(0.07), style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(135))
                .padding(width / 2)
            Circle()
                .trim(from: 0, to: sweep * progress)
                .stroke(tint, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(135))
                .padding(width / 2)
            if showsNeedle {
                Capsule()
                    .fill(Theme.ink)
                    .frame(width: max(3, size * 0.035), height: size * 0.3)
                    .offset(y: -size * 0.15)
                    .rotationEffect(.degrees(-135 + 270 * progress))
                Circle()
                    .fill(Theme.ink)
                    .frame(width: size * 0.11, height: size * 0.11)
            }
            if showsNumber {
                Text(score.map { "\(Int(($0 * 100).rounded()))" } ?? "–")
                    .font(Theme.number(size * (showsNeedle ? 0.2 : 0.3), .bold))
                    .foregroundStyle(tint)
                    .offset(y: showsNeedle ? size * 0.3 : size * 0.02)
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(.spring(response: 1.1, dampingFraction: 0.75).delay(0.05)) { progress = score ?? 0 }
        }
        .onChange(of: score) { _, value in
            withAnimation(.spring(response: 1.1, dampingFraction: 0.75)) { progress = value ?? 0 }
        }
    }
}

struct CategoryTab: View {
    let category: LighthouseCategory
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Dial(score: category.score, size: 78)
                Text(category.title)
                    .font(.system(size: 12, weight: selected ? .semibold : .medium, design: .rounded))
                    .foregroundStyle(selected ? Theme.ink : Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .fill(selected ? Color.white.opacity(0.06) : (hovering ? Color.white.opacity(0.03) : .clear))
            )
            .overlay(alignment: .bottom) {
                Capsule()
                    .fill(Theme.color(for: category.score))
                    .frame(width: selected ? 26 : 0, height: 3)
                    .offset(y: 1)
            }
            .offset(y: hovering && !selected ? -2 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
                .pointer()
        .onHover { hovering = $0 }
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: hovering)
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: selected)
    }
}

struct DeviceToggle: View {
    @Binding var selection: Strategy
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Strategy.allCases) { item in
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { selection = item }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 12, weight: .semibold))
                        Text(item.title)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(selection == item ? Color.black.opacity(0.85) : Theme.muted)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background {
                        if selection == item {
                            Capsule()
                                .fill(Theme.ink)
                                .matchedGeometryEffect(id: "device", in: namespace)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .pointer()
            }
        }
        .padding(4)
        .background(Capsule().fill(Color.white.opacity(0.05)))
        .overlay(Capsule().strokeBorder(Theme.line))
    }
}
