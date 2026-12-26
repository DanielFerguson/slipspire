import SwiftUI

struct Home: View {
    @Environment(Session.self) private var game
    @Environment(\.accessibilityReduceMotion) private var systemReduced

    // Starting a course immediately writes its bookmark. Keep the departing
    // title and button from changing to "Resume" during that transition.
    private let nextIndex: Int
    private let canResume: Bool
    private let allClear: Bool
    private let cleared: Int
    private let chapter: Chapter

    init(game: Session) {
        let resume = game.resumeIndex
        let cleared = game.cleared
        nextIndex = resume ?? min(cleared, game.courses.count - 1)
        canResume = resume != nil
        allClear = game.allClear
        self.cleared = cleared
        chapter = game.chapters[game.chapterIndex(nextIndex)]
    }

    private var playName: String {
        if canResume { return "Resume" }
        if allClear { return "Choose a course" }
        return cleared == 0 ? "Start sliding" : "Continue"
    }

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 690
            let focus = game.courses[nextIndex]
            let finished = chapter.range.filter { game.progress.records[game.courses[$0].id] != nil }.count
            VStack(spacing: 0) {
                HStack {
                    StarTotal()
                    Spacer()
                    RoundButton(symbol: "gearshape.fill", title: "Settings") { game.sheet = .settings }
                        .accessibilityIdentifier("settings")
                }
                .padding(.top, 9)
                Spacer(minLength: 6)

                VStack(spacing: compact ? 8 : 15) {
                    HomeMascot(side: min(proxy.size.width * 0.60, proxy.size.height * 0.295),
                               victory: allClear, reduced: systemReduced || game.reduced)
                    Text("SLIPSPIRE")
                        .font(.system(size: 73, weight: .black, design: .rounded))
                        .tracking(-2.6)
                        .lineLimit(1)
                        .minimumScaleFactor(0.45)
                        .foregroundStyle(.linearGradient(colors: [.white, .white, Color(red: 0.55, green: 0.89, blue: 1)],
                                                         startPoint: .top, endPoint: .bottom))
                        .shadow(color: Color(red: 0, green: 0.38, blue: 0.68), radius: 0, y: 4)
                        .shadow(color: .cyan.opacity(0.36), radius: 20)
                        .accessibilityLabel("Slipspire")
                    Text(allClear && !canResume ? "Every beacon lit." : (cleared > 0 || canResume ? focus.name : "Find your line. Reach the beacon."))
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.frost).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 18)

                VStack(spacing: compact ? 20 : 30) {
                    VStack(spacing: 12) {
                        HStack {
                            Text(chapter.title).iceLabel()
                            Spacer()
                            Text("\(finished) / \(chapter.range.count) cleared")
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(Color.mintIce)
                        }
                        HStack(spacing: 4) {
                            ForEach(chapter.range, id: \.self) { index in
                                Capsule().fill(game.progress.records[game.courses[index].id] != nil ? Color.mintIce : Color.frost.opacity(0.20))
                                    .frame(height: 7)
                            }
                        }
                        .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 4)

                    PrimaryButton(label: playName, systemImage: "play.fill") {
                        if allClear && !canResume { game.showCourses(at: nextIndex) }
                        else { game.play(nextIndex) }
                    }
                    .accessibilityIdentifier("start")

                    HStack(spacing: 0) {
                        Button { game.showCourses(at: nextIndex) } label: {
                            Label("Courses", systemImage: "square.grid.2x2.fill")
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .accessibilityIdentifier("courseList")
                        Rectangle().fill(.white.opacity(0.22)).frame(width: 1, height: 21)
                        Button { game.sheet = .instructions } label: {
                            Label("How to play", systemImage: "questionmark.circle.fill")
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                    }
                    .buttonStyle(Press())
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.8)
                }
                .padding(.horizontal, 6)
                .padding(.bottom, compact ? 8 : 26)
            }
            .padding(.horizontal, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

private struct HomeMascot: View {
    let side: CGFloat
    let victory: Bool
    let reduced: Bool
    @State private var floating = false

    var body: some View {
        let high = floating && !reduced
        ZStack {
            Circle().fill(.radialGradient(colors: [.cyan.opacity(0.4), .clear], center: .center,
                                          startRadius: 0, endRadius: side * 0.49))
                .scaleEffect(1.4)
            Ellipse()
                .fill(.cyan.opacity(0.2))
                .overlay(Ellipse().stroke(Color.mintIce.opacity(0.52), lineWidth: 1.5))
                .frame(width: side * 0.67, height: side * 0.083)
                .scaleEffect(high ? 0.88 : 1)
                .opacity(high ? 0.72 : 1)
                .offset(y: side * 0.445)
                .blur(radius: 2)
            Art(victory ? "victory-mascot-v1" : "home-mascot-v1")
                .rotationEffect(.degrees(high ? 4 : -4))
                .shadow(color: .cyan.opacity(0.30), radius: 18)
                .offset(y: high ? -side * 0.04 : side * 0.01)
            Image(systemName: "sparkle").font(.system(size: 23))
                .scaleEffect(high ? 0.69 : 1)
                .rotationEffect(.degrees(high ? 18 : 0))
                .offset(x: -side * 0.49, y: -side * 0.11)
            Image(systemName: "sparkles").font(.system(size: 29)).foregroundStyle(Color.mintIce)
                .scaleEffect(high ? 1.09 : 0.89)
                .offset(x: side * 0.44, y: -side * 0.30)
        }
        .animation(reduced ? nil : .easeInOut(duration: 2.25).repeatForever(autoreverses: true), value: high)
        .onAppear { floating = true }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}
