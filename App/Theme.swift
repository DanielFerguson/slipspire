import SwiftUI

extension Color {
    static let polar = Color(red: 0.018, green: 0.062, blue: 0.15)
    static let lagoon = Color(red: 0.12, green: 0.86, blue: 0.88)
    static let mintIce = Color(red: 0.48, green: 1, blue: 0.9)
    static let frost = Color(red: 0.70, green: 0.87, blue: 1)
    static let sun = Color(red: 1, green: 0.83, blue: 0.35)
}

struct Art: View {
    let name: String
    init(_ name: String) { self.name = name }

    // These are standalone PNGs in a bundle folder, not asset catalog names.
    static func image(_ name: String) -> Image {
        if let png = UIImage(named: "Artwork/" + name + ".png") {
            return Image(uiImage: png)
        }
        assertionFailure("Missing artwork: " + name)
        return Image(systemName: "snowflake")
    }

    var body: some View {
        Self.image(name)
            .resizable()
            .scaledToFit()
            .accessibilityHidden(true)
    }
}

struct Aurora: View {
    let home: Bool
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.polar
                Art.image(home ? "home-atmosphere-v1" : "gameplay-atmosphere-v1")
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                LinearGradient(colors: [.polar.opacity(0.08), .clear, .polar.opacity(0.58)],
                               startPoint: .top, endPoint: .bottom)
                if home {
                    Canvas { context, size in
                        for i in 0..<65 {
                            let x = Double((i * 157 + i * i) % 313) / 313 * size.width
                            let y = Double((i * 89 + 26) % 197) / 197 * size.height
                            let r = i.isMultiple(of: 4) ? 2.7 : 1.5
                            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
                                         with: .color(.white.opacity(i.isMultiple(of: 3) ? 0.8 : 0.4)))
                        }
                    }
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct Glass: ViewModifier {
    var radius: CGFloat
    func body(content: Content) -> some View {
        content.background {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.09, green: 0.23, blue: 0.39).opacity(0.91),
                                               Color.polar.opacity(0.93)], startPoint: .top, endPoint: .bottom))
                .overlay {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(.linearGradient(colors: [.frost.opacity(0.52), .frost.opacity(0.16)],
                                                      startPoint: .topLeading, endPoint: .bottomTrailing))
                }
        }
    }
}

extension View {
    func iceGlass(_ radius: CGFloat = 18) -> some View { modifier(Glass(radius: radius)) }
    func iceLabel() -> some View {
        self.font(.system(size: 12, weight: .heavy, design: .rounded)).tracking(1.4)
            .foregroundStyle(Color.frost).textCase(.uppercase).lineLimit(1).minimumScaleFactor(0.8)
    }
}

struct Press: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduce
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(enabled ? (configuration.isPressed ? 0.76 : 1) : 0.63)
            .scaleEffect(configuration.isPressed && !reduce ? 0.97 : 1)
    }
}

struct PrimaryButton: View {
    let label: String
    let systemImage: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage).font(.system(size: 18, weight: .black))
                Text(label).font(.system(size: 21, weight: .heavy, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            .foregroundStyle(Color.polar)
            .background {
                let shape = RoundedRectangle(cornerRadius: 21, style: .continuous)
                shape.fill(Color(red: 0.01, green: 0.42, blue: 0.57)).offset(y: 5)
                shape.fill(.linearGradient(colors: [.mintIce, .lagoon], startPoint: .top, endPoint: .bottom))
                    .overlay(shape.strokeBorder(.white.opacity(0.57), lineWidth: 1.5))
            }
            .shadow(color: .lagoon.opacity(0.21), radius: 15, y: 3)
        }
        .buttonStyle(Press())
        .accessibilityLabel(label)
    }
}

struct RoundButton: View {
    let symbol: String
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .bold))
                .frame(width: 47, height: 47)
                .iceGlass(24)
        }
        .buttonStyle(Press())
        .accessibilityLabel(title)
    }
}

struct StarTotal: View {
    @Environment(Session.self) var game
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "star.fill").foregroundStyle(Color.sun)
            Text("\(game.stars)").monospacedDigit().fontWeight(.heavy)
            Text("/ \(game.courses.count * 3)").foregroundStyle(Color.frost).fontWeight(.semibold)
        }
        .font(.system(size: 16, design: .rounded))
        .frame(height: 42)
        .padding(.horizontal, 15)
        .iceGlass(22)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(game.stars) of \(game.courses.count * 3) stars")
    }
}

struct RootView: View {
    @Environment(Session.self) private var game
    @Environment(\.accessibilityReduceMotion) private var systemReduced

    var body: some View {
        @Bindable var game = game
        ZStack {
            Aurora(home: game.page == .home)
            switch game.page {
            case .home: Home()
            case .courses: CourseList()
            case .game: GameView()
            }
        }
        .fontDesign(.rounded)
        .foregroundStyle(.white)
        .animation(game.reduced || systemReduced ? nil : .easeOut(duration: 0.21), value: game.page)
        .sheet(item: $game.sheet) { item in
            Preferences(page: item)
                .presentationBackground(Color.polar)
                .presentationDragIndicator(.visible)
                .presentationDetents([.large])
        }
    }
}
