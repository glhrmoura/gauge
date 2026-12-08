import SwiftUI

enum Theme {
    static let brand = Color(red: 0.05, green: 0.81, blue: 0.42)
    static let brandDeep = Color(red: 0.03, green: 0.6, blue: 0.31)
    static let poorDeep = Color(red: 0.8, green: 0.25, blue: 0.22)
    static let good = Color(red: 0.05, green: 0.81, blue: 0.42)
    static let average = Color(red: 1.0, green: 0.66, blue: 0.13)
    static let poor = Color(red: 1.0, green: 0.36, blue: 0.31)

    static let ink = Color(red: 0.96, green: 0.96, blue: 0.97)
    static let base = Color(red: 0.067, green: 0.071, blue: 0.075)
    static let rail = Color(red: 0.086, green: 0.09, blue: 0.094)
    static let panel = Color(red: 0.11, green: 0.114, blue: 0.122)
    static let line = Color.white.opacity(0.1)
    static let muted = Color.white.opacity(0.66)
    static let faint = Color.white.opacity(0.45)

    static let radiusSmall: CGFloat = 10
    static let radius: CGFloat = 18
    static let gutter: CGFloat = 32

    static func color(for score: Double?) -> Color {
        guard let score else { return faint }
        if score >= 0.9 { return good }
        if score >= 0.5 { return average }
        return poor
    }

    static func number(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .rounded)
    }
}

struct Eyebrow: View {
    let text: String
    var color: Color = Theme.muted

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(color)
    }
}

struct Backdrop: View {
    var body: some View {
        Theme.base.ignoresSafeArea()
    }
}

struct Panel<Content: View>: View {
    var padding: CGFloat = 22
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.line))
    }
}

struct HoverLift: ViewModifier {
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .offset(y: hovering ? -2 : 0)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: hovering)
            .onHover { hovering = $0 }
    }
}

struct PointerCursor: ViewModifier {
    func body(content: Content) -> some View {
        content.pointerStyle(.link)
    }
}

struct ShapeHover<S: Shape>: ViewModifier {
    let shape: S
    @Binding var hovering: Bool
    @Environment(\.isEnabled) private var enabled
    @State private var size: CGSize = .zero

    func body(content: Content) -> some View {
        content
            .contentShape(shape)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .onContinuousHover { phase in
                switch phase {
                case .active(let point):
                    let inside = shape.path(in: CGRect(origin: .zero, size: size)).contains(point)
                    if inside != hovering { hovering = inside }
                case .ended:
                    if hovering { hovering = false }
                }
            }
            .pointerStyle(hovering && enabled ? .link : nil)
    }
}

extension View {
    func hoverLift() -> some View { modifier(HoverLift()) }
    func pointer() -> some View { modifier(PointerCursor()) }
    func shapeHover<S: Shape>(_ shape: S, hovering: Binding<Bool>) -> some View { modifier(ShapeHover(shape: shape, hovering: hovering)) }
}

struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.brandDeep
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        ZStack {
            configuration.label
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundStyle(enabled ? Color.white : Theme.ink)
            .padding(.horizontal, 20)
            .frame(height: 44)
            .background(Capsule().fill(enabled ? (hovering ? tint.opacity(0.88) : tint) : Theme.panel))
            .overlay(Capsule().strokeBorder(enabled ? .clear : Theme.line))
            .offset(y: hovering && enabled ? -1 : 0)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.15), value: hovering)
        }
        .shapeHover(Capsule(), hovering: $hovering)
    }
}

struct ChipButtonStyle: ButtonStyle {
    var active = false
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        ZStack {
            configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Theme.ink.opacity(hovering ? 1 : 0.88))
            .padding(.horizontal, 14)
            .frame(height: 34)
            .background(
                RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.09 : 0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous)
                    .strokeBorder(active ? Theme.brand.opacity(0.45) : Theme.line)
            )
            .offset(y: hovering ? -2 : 0)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.15), value: hovering)
        }
        .shapeHover(RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous), hovering: $hovering)
    }
}

struct ScoreShape: View {
    let score: Double?
    var size: CGFloat = 9

    var body: some View {
        let color = Theme.color(for: score)
        Group {
            if let score, score >= 0.9 {
                Circle().fill(color)
            } else if let score, score >= 0.5 {
                RoundedRectangle(cornerRadius: 1.5).fill(color)
            } else if score != nil {
                Triangle().fill(color)
            } else {
                Circle().strokeBorder(color, lineWidth: 1.5)
            }
        }
        .frame(width: size, height: size)
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}
