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

    // Resolve frequently redrawn sprites once. Decoding full-size PNGs or
    // looking them up by bundle path inside a flight wastes the first frames.
    private static var sprites: [String: Image] = [:]

    static func prepareSprites() async {
        let names = ["player-token", "goal-beacon", "victory-mascot", "blocker-stone",
                     "movable-block", "current", "ridge", "fragile-fresh", "fragile-cracked",
                     "fragile-breaking", "whiteout", "goal-seal", "pressure-on", "pressure-off",
                     "toggle-on", "toggle-off", "gate-open", "gate-closed", "rune", "rune-collected"]
        for base in names {
            guard !Task.isCancelled else { return }
            let key = base + "-v1"
            guard sprites[key] == nil, let image = UIImage(named: "Artwork/" + key + ".png") else { continue }
            if let decoded = await image.byPreparingThumbnail(ofSize: CGSize(width: 384, height: 384)) {
                sprites[key] = Image(uiImage: decoded)
            }
        }
    }

    // These are standalone PNGs in a bundle folder, not asset catalog names.
    static func image(_ name: String) -> Image {
        if let sprite = sprites[name] { return sprite }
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
    var region = "foundation"

    private static let scenes: [String: UIImage] = {
        guard let atlas = UIImage(named: "Artwork/landscapes-v1.png")?.cgImage else { return [:] }
        var images: [String: UIImage] = [:]
        let worlds = ["powder", "ridges", "currents", "shifting", "fracture", "mechanisms", "summit", "fireworks"]
        for (index, id) in worlds.enumerated() {
            let rect = CGRect(x: index % 4 * atlas.width / 4 + 2, y: index / 4 * atlas.height / 2 + 2,
                              width: atlas.width / 4 - 4, height: atlas.height / 2 - 4)
            if let slice = atlas.cropping(to: rect) { images[id] = UIImage(cgImage: slice) }
        }
        return images
    }()

    private var landscape: Image {
        if home { return Art.image("home-atmosphere-v1") }
        if let scene = Self.scenes[region] { return Image(uiImage: scene) }
        return Art.image("gameplay-atmosphere-v1")
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.polar
                landscape
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                LinearGradient(colors: [.polar.opacity(home ? 0.08 : 0.65), .clear, .polar.opacity(home ? 0.58 : 0.86)],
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
        self.font(.system(.caption, design: .rounded, weight: .heavy)).tracking(1.1)
            .foregroundStyle(Color.frost).textCase(.uppercase).lineLimit(1).minimumScaleFactor(0.8)
    }
}

struct Press: ButtonStyle {
    @Environment(Session.self) private var game
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduce
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(enabled || game.gliding ? (configuration.isPressed ? 0.76 : 1) : 0.63)
            .scaleEffect(configuration.isPressed && !reduce && !game.reduced ? 0.97 : 1)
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
                Text(label).font(.system(.title3, design: .rounded, weight: .heavy))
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
    @Environment(Session.self) private var game
    var body: some View {
        Button { game.sheet = .progress } label: { StarScore() }
            .buttonStyle(Press())
            .accessibilityHint("View stars, Solo and Whiteout challenges")
    }
}

private struct StarScore: View {
    @Environment(Session.self) var game
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "star.fill").foregroundStyle(Color.sun)
            Text("\(game.stars)").monospacedDigit().fontWeight(.heavy)
            Text("/ \(game.courses.count * 3)").foregroundStyle(Color.frost).fontWeight(.semibold)
        }
        .font(.system(size: 16, design: .rounded))
        .frame(height: 44)
        .padding(.horizontal, 15)
        .iceGlass(22)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(game.stars) of \(game.courses.count * 3) stars")
    }
}

// Only the backdrop needs continuous scroll updates. Session.browsing stays
// discrete for course selection, VoiceOver announcements and saved navigation.
struct ChapterPosition: PreferenceKey {
    static let defaultValue: CGFloat? = nil
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
        value = nextValue() ?? value
    }
}

private struct CourseBackdrop: View {
    let page: Session.Page
    let chapters: [Chapter]
    let index: Int
    let swipe: CGFloat?
    let reduced: Bool

    var body: some View {
        let raw = page == .courses && !reduced ? swipe ?? CGFloat(index) : CGFloat(index)
        let position = min(CGFloat(chapters.count - 1), max(0, raw))
        let lower = Int(position)
        let upper = Int(position.rounded(.up))
        ZStack {
            if page == .home {
                Aurora(home: true)
            } else {
                // Keep the lower scene opaque. The upper scene dissolves in
                // with the finger and retraces exactly if a swipe reverses.
                ForEach(lower...upper, id: \.self) { i in
                    Aurora(home: false, region: chapters[i].id)
                        .opacity(i == lower ? 1 : Double(position - CGFloat(lower)))
                }
            }
        }
        .background(Color.polar.ignoresSafeArea())
        .animation(reduced ? nil : .easeInOut(duration: 0.20), value: page)
        .animation(reduced ? nil : .easeInOut(duration: 0.20), value: page == .game ? index : nil)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct RootView: View {
    @Environment(Session.self) private var game
    @Environment(\.accessibilityReduceMotion) private var systemReduced

    var body: some View {
        @Bindable var game = game
        let reduced = game.reduced || systemReduced
        let page = game.page
        let chapters = game.chapters
        let region = page == .game ? game.chapterIndex(game.index) : game.browsing
        ZStack {
            // A page always leaves toward its own entry point. Reversing a
            // navigation also reverses the choreography, including mid-flight.
            switch page {
            case .home:
                Home(game: game)
                    .transition(reduced ? .identity : .offset(x: -36).combined(with: .opacity))
            case .courses:
                CourseList(progress: game.progress, cleared: game.cleared)
                    .transition(reduced ? .identity : .offset(y: 28).combined(with: .opacity))
            case .game:
                GameView()
                    .transition(reduced ? .identity : .offset(x: 36).combined(with: .opacity))
            }
        }
        .fontDesign(.rounded)
        .foregroundStyle(.white)
        .task { await Art.prepareSprites() }
        .animation(reduced ? nil : .smooth(duration: 0.26), value: page)
        .backgroundPreferenceValue(ChapterPosition.self) { swipe in
            CourseBackdrop(page: page, chapters: chapters, index: region, swipe: swipe, reduced: reduced)
        }
        .accessibilityHidden(game.sheet != nil)
        .sheet(item: $game.sheet) { item in
            Preferences(page: item)
                .presentationBackground(Color.polar)
                .presentationDragIndicator(.visible)
                .presentationDetents([.large])
        }
    }
}

// A small cut through the vane keeps the Solo mark readable at 13 points.
struct SoloMark: View {
    var size: CGFloat = 16
    var body: some View {
        Path { path in
            path.move(to: .init(x: 0.02, y: 0.91))
            path.addLine(to: .init(x: 0.21, y: 0.72))
            path.addCurve(to: .init(x: 0.94, y: 0.04), control1: .init(x: 0.08, y: 0.35),
                          control2: .init(x: 0.57, y: 0.01))
            path.addQuadCurve(to: .init(x: 0.82, y: 0.45), control: .init(x: 0.94, y: 0.26))
            path.addLine(to: .init(x: 0.61, y: 0.50))
            path.addLine(to: .init(x: 0.77, y: 0.54))
            path.addQuadCurve(to: .init(x: 0.38, y: 0.76), control: .init(x: 0.61, y: 0.79))
            path.addLine(to: .init(x: 0.68, y: 0.32))
            path.addLine(to: .init(x: 0.10, y: 0.98))
            path.closeSubpath()
        }
        .transform(CGAffineTransform(scaleX: size, y: size))
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
