import SwiftUI

enum Look {
    static let body = Color(white: 0.043)
    static let notchBody = Color.black
    static let raised = Color.white.opacity(0.075)
    static let bubble = Color.white.opacity(0.115)
    static let sheet = Color(white: 0.125)
    static let hover = Color.white.opacity(0.08)
    static let text = Color.white.opacity(0.92)
    static let soft = Color.white.opacity(0.58)
    static let faint = Color.white.opacity(0.36)
    static let waiting = Color(red: 1.0, green: 0.80, blue: 0.26)
    static let working = Color(red: 0.24, green: 0.80, blue: 0.47)
    static let sending = Color(red: 0.45, green: 0.68, blue: 1.0)
    static let send = Color(red: 0.23, green: 0.51, blue: 0.98)

    static let tiles: [(Color, Color)] = [
        (Color(red: 0.36, green: 0.49, blue: 0.95), Color(red: 0.24, green: 0.34, blue: 0.80)),
        (Color(red: 0.86, green: 0.50, blue: 0.31), Color(red: 0.70, green: 0.34, blue: 0.20)),
        (Color(red: 0.26, green: 0.64, blue: 0.58), Color(red: 0.14, green: 0.47, blue: 0.44)),
        (Color(red: 0.74, green: 0.42, blue: 0.72), Color(red: 0.55, green: 0.28, blue: 0.56)),
        (Color(red: 0.52, green: 0.62, blue: 0.30), Color(red: 0.36, green: 0.46, blue: 0.19)),
        (Color(red: 0.88, green: 0.43, blue: 0.50), Color(red: 0.71, green: 0.27, blue: 0.36)),
        (Color(red: 0.35, green: 0.60, blue: 0.80), Color(red: 0.20, green: 0.43, blue: 0.63)),
        (Color(red: 0.58, green: 0.49, blue: 0.86), Color(red: 0.41, green: 0.33, blue: 0.70))
    ]

    static func tile(_ index: Int) -> LinearGradient {
        let pair = tiles[index % tiles.count]
        return LinearGradient(colors: [pair.0, pair.1], startPoint: .top, endPoint: .bottom)
    }

    @MainActor static var shadowSign = 1.0
    static let bodyFont = Font.system(size: 13)
    static let lineSpacing = 5.0
}

struct BodyShape: Shape {
    var frame: DockFrame
    var layout: DockLayout
    func path(in rect: CGRect) -> Path { Path(DockPath(layout: layout).body(frame)) }
}

struct AvatarTile: View {
    let bot: Bot?
    let size: Double

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * Size.tileCorner, style: .continuous)
        ZStack {
            if let image = bot?.image {
                shape.fill(Look.raised)
                Image(nsImage: image).resizable().interpolation(.high).scaledToFill()
            } else if let bot {
                shape.fill(Look.tile(bot.tint))
                Text(bot.initial).font(.system(size: size * 0.46, weight: .semibold, design: .rounded)).foregroundStyle(.white)
            } else {
                shape.fill(Look.raised)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
    }
}

struct StateDot: View {
    let state: BotState
    var size = 8.0

    var body: some View {
        switch state {
        case .waiting: Circle().fill(Look.waiting).frame(width: size, height: size)
        case .working: Circle().fill(Look.working).frame(width: size, height: size)
        case .quiet: Circle().strokeBorder(Color.white.opacity(0.42), lineWidth: 1.5).frame(width: size, height: size)
        }
    }
}

struct QuietButton: ButtonStyle {
    var padding = EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12)
    var radius = 10.0
    var filled = true

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, padding: padding, radius: radius, filled: filled) }

    private struct Face: View {
        let configuration: Configuration
        let padding: EdgeInsets
        let radius: Double
        let filled: Bool
        @State private var over = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            configuration.label
                .padding(padding)
                .background(shape.fill(Color.white.opacity((filled ? 0.10 : 0) + (configuration.isPressed ? 0.10 : over ? 0.06 : 0))))
                .contentShape(shape)
                .onHover { over = $0 }
        }
    }
}
