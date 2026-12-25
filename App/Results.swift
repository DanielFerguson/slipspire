import SwiftUI

struct Results: View {
    @Environment(Session.self) private var game
    @State private var appeared = false
    @AccessibilityFocusState private var focus: Bool

    private var heading: String {
        if game.whiteoutActive && !game.run.assisted { return "Whiteout cleared!" }
        if game.finale { return "Summit reached!" }
        if game.chapterEnd { return "\(game.chapter.title) complete!" }
        if let best = game.previousBest, game.run.count < best { return "New best!" }
        return "Course cleared!"
    }

    private var advice: String {
        let over = game.run.count - game.course.par
        if over > 0 && !game.run.clean { return "Try \(game.course.par) moves without Undo for all three stars." }
        if over > 0 { return "\(over) \(over == 1 ? "move" : "moves") over target. Replay to trim your route." }
        if !game.run.clean { return "Replay without Undo for the Clean star." }
        if game.run.assisted { return "Replay without Show move to earn Solo." }
        if game.whiteoutActive { return "You found the beacon through the snow." }
        if game.finale { return "All \(game.courses.count) beacons lit. \(game.stars) stars collected." }
        if game.chapterEnd { return "Next stop, \(game.courses[game.index + 1].chapter)." }
        return "Shortest route, with no undo or move reveal."
    }

    var body: some View {
        ZStack {
            if game.chapterEnd {
                Aurora(home: false, region: "fireworks")
            } else {
                Color.polar.opacity(0.94).ignoresSafeArea()
            }
            GeometryReader { proxy in
                let compact = proxy.size.height < 700
                ViewThatFits(in: .vertical) {
                    panel(compact: compact).fixedSize(horizontal: false, vertical: true)
                    ScrollView { panel(compact: true) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, compact ? 13 : 20)
                .padding(.vertical, 6)
            }
        }
        .accessibilityAddTraits(.isModal)
        .onAppear {
            appeared = true
            focus = true
        }
    }

    private func panel(compact: Bool) -> some View {
        let count = game.run.count
        let record = game.progress.records[game.course.id]
        return VStack(spacing: compact ? 11 : 16) {
            celebration(compact)
            VStack(spacing: 5) {
                Text(heading)
                    .font(.system(.title, design: .rounded, weight: .heavy))
                    .minimumScaleFactor(0.72).lineLimit(2)
                    .accessibilityIdentifier("result")
                    .accessibilityFocused($focus)
                Text("\(game.course.name) in \(count) \(count == 1 ? "move" : "moves")")
                    .font(.headline).foregroundStyle(Color.frost)
            }
            VStack(spacing: 9) {
                HStack(spacing: 5) {
                    Text("This run").iceLabel()
                    if !game.run.assisted {
                        HStack(spacing: 4) {
                            if game.whiteoutActive { Image(systemName: "snowflake") } else { SoloMark(size: 14) }
                            Text(game.whiteoutActive ? "Whiteout" : "Solo")
                        }
                            .font(.system(.caption, design: .rounded, weight: .heavy))
                            .foregroundStyle(Color.mintIce)
                    }
                }
                HStack {
                    medal("Clear", earned: true, order: 0)
                    medal("Target", earned: count == game.course.par, order: 1)
                    medal("Clean", earned: game.run.clean, order: 2)
                }
                Text(advice)
                    .font(.system(.subheadline, design: .rounded, weight: .medium))
                    .foregroundStyle(Color.frost).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
            Divider().overlay(Color.frost.opacity(0.35))
            HStack(spacing: 4) {
                Text("All runs")
                Image(systemName: "star.fill").foregroundStyle(Color.sun)
                Text("\(record?.medals(game.course) ?? 0)/3  ·  Best \(record?.best ?? count)  ·  Target \(game.course.par)")
            }
            .font(.system(.subheadline, design: .rounded, weight: .bold))
            .minimumScaleFactor(0.74)
            .foregroundStyle(Color.mintIce)
            .accessibilityElement(children: .combine)
            PrimaryButton(label: nextLabel, systemImage: game.finale ? "flag.checkered" : "arrow.right") {
                if game.finale { game.showCourses(at: game.index) } else { game.play(game.index + 1) }
            }
            .accessibilityIdentifier("next")
            HStack {
                Button("Replay") { game.play(game.index, resume: false) }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("replay")
                if game.course.whiteout && !game.whiteoutActive && !game.progress.options.whiteout {
                    Button("Whiteout") { game.play(game.index, resume: false, whiteout: true) }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(Color.mintIce)
                        .accessibilityHint("Replay with fading ice. Earn a snowflake without using Show move.")
                        .accessibilityIdentifier("whiteout")
                }
                Button(game.finale ? "Home" : "Courses") {
                    if game.finale { game.page = .home } else { game.showCourses(at: game.index) }
                }
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .font(.headline)
            .minimumScaleFactor(0.8)
            .buttonStyle(Press())
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, compact ? 14 : 20)
        .padding(.vertical, compact ? 12 : 19)
        .iceGlass(28)
    }

    private var nextLabel: String {
        if game.finale { return "View courses" }
        if game.chapterEnd { return "Explore \(game.courses[game.index + 1].chapter)" }
        return game.progress.bookmarks[game.courses[game.index + 1].id] == nil ? "Next course" : "Resume next course"
    }

    private func celebration(_ compact: Bool) -> some View {
        ZStack {
            if game.chapterEnd {
                ChapterArt(id: game.chapter.id)
                    .clipShape(.rect(cornerRadius: 17))
                    .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(Color.sun.opacity(0.7)))
            }
            ForEach(0..<(game.chapterEnd ? 10 : 4), id: \.self) { i in
                let theta = 2 * Double.pi * (Double(i) + 0.33) / (game.chapterEnd ? 10 : 4)
                Image(systemName: "sparkle")
                    .foregroundStyle(i.isMultiple(of: 2) ? Color.sun : Color.mintIce)
                    .font(.system(size: i.isMultiple(of: 3) ? 14 : 9))
                    .offset(x: (game.chapterEnd ? 109 : 67) * cos(theta), y: (compact ? 30 : 41) * sin(theta))
                    .scaleEffect(appeared || game.reduced ? 1 : 0.08)
                    .animation(game.reduced ? nil : .spring(duration: 0.56, bounce: 0.27).delay(Double(i) * 0.025), value: appeared)
            }
            Art("victory-mascot-v1")
                .shadow(color: .cyan.opacity(0.58), radius: 12)
                .rotationEffect(.degrees(appeared || game.reduced ? -4 : -26))
                .animation(game.reduced ? nil : .spring(duration: 0.44, bounce: 0.45), value: appeared)
        }
        .frame(height: game.chapterEnd ? (compact ? 96 : 120) : (compact ? 74 : 104))
        .accessibilityHidden(true)
    }

    private func medal(_ label: String, earned: Bool, order: Int) -> some View {
        VStack(spacing: 5) {
            Image(systemName: earned ? "star.fill" : "star")
                .foregroundStyle(earned ? Color.sun : Color.frost.opacity(0.52))
                .font(.system(size: 35, weight: .bold))
                .shadow(color: earned ? .sun.opacity(0.36) : .clear, radius: 7)
                .scaleEffect(appeared || game.reduced || !earned ? 1 : 0.05)
                .animation(game.reduced ? nil : .spring(duration: 0.4, bounce: 0.48).delay(0.1 + Double(order) * 0.12), value: appeared)
            Text(label).iceLabel().dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label + (earned ? " earned" : " missed"))
    }
}
