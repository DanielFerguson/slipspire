import SwiftUI

struct Results: View {
    let onPlay: (Int, Bool, Bool?) -> Void

    @Environment(Session.self) private var game
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @State private var started: ContinuousClock.Instant?
    @AccessibilityFocusState private var focus: Bool

    private var earned: [Bool] { [true, game.run.count <= game.course.par, game.run.clean] }
    private var perfect: Bool { !game.run.assisted && earned.allSatisfy { $0 } }

    private var heading: String {
        if game.whiteoutActive && !game.run.assisted { return "Whiteout cleared!" }
        if game.finale { return "Summit reached!" }
        if game.chapterEnd { return "\(game.chapter.title) complete!" }
        if let best = game.previousBest, game.run.count < best { return "New best!" }
        if perfect { return "Perfect glide!" }
        return "Course cleared!"
    }

    private var advice: String {
        let over = game.run.count - game.course.par
        if over > 0 && !game.run.clean {
            return "Try \(game.course.par) \(game.course.par == 1 ? "move" : "moves") without Undo for all three stars."
        }
        if over > 0 { return "\(over) \(over == 1 ? "move" : "moves") over target. Replay to trim your route." }
        if !game.run.clean { return "Replay without Undo for the Clean star." }
        if game.run.assisted { return "Replay without Show move to earn Solo." }
        if game.whiteoutActive { return "You found the beacon through the snow." }
        #if DEBUG
        if game.isPlaytesting && game.finale { return "Summit rehearsal complete. Your campaign is unchanged." }
        #endif
        if game.finale { return "All \(game.courses.count) beacons lit. \(game.stars) stars collected." }
        if game.chapterEnd { return "Next stop, \(game.courses[game.index + 1].chapter)." }
        return "Shortest route without Undo or Show move."
    }

    var body: some View {
        ZStack {
            if game.chapterEnd {
                Aurora(home: false, region: "fireworks")
            } else {
                Color.polar.opacity(0.88).ignoresSafeArea()
            }
            GeometryReader { proxy in
                let compact = proxy.size.height < 700
                ViewThatFits(in: .vertical) {
                    panel(compact: compact).fixedSize(horizontal: false, vertical: true)
                    ScrollView { panel(compact: true).fixedSize(horizontal: false, vertical: true) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, compact ? 13 : 20)
                .padding(.vertical, 6)
            }
        }
        .onAppear { focus = true }
        .task(id: game.attemptID) { await celebrate() }
    }

    // The same clock drives both the star pulses and the feedback cues.
    // Attach one task to the result, outside both ViewThatFits candidates.
    private static let beats = [0.19, 0.39, 0.59]
    private static let finish = 1.18

    private func celebrate() async {
        let id = game.attemptID
        let awards = earned
        let start = ContinuousClock.now
        started = start
        defer { if started == start { started = nil } }
        do {
            for index in awards.indices where awards[index] {
                let cue = start + .seconds(Self.beats[index])
                try await Task.sleep(until: cue, clock: .continuous)
                guard started == start, game.attemptID == id, game.resultVisible, game.page == .game else { return }
                // Don't play a backlog of sounds when returning to the app.
                if ContinuousClock.now < cue + .milliseconds(150) { game.rewardFeedback(index) }
            }
            try await Task.sleep(until: start + .seconds(Self.finish), clock: .continuous)
        } catch { return }
    }

    // The static view is the finished artwork. No lifecycle callback,
    // animation completion or timer is needed to make an earned star visible.
    @ViewBuilder
    private func timed<Content: View>(@ViewBuilder content: @escaping (Double) -> Content) -> some View {
        if let started, !reduceMotion, !game.reduced {
            TimelineView(.animation) { _ in
                content((ContinuousClock.now - started) / .seconds(1))
            }
        } else {
            content(Self.finish)
        }
    }

    private func play(_ index: Int, resume: Bool = true, whiteout: Bool? = nil) {
        started = nil
        onPlay(index, resume, whiteout)
    }

    private func panel(compact: Bool) -> some View {
        let count = game.run.count
        let record = game.progress.records[game.course.id]
        return VStack(spacing: compact ? 11 : 16) {
            timed { time in celebration(compact, time: time) }
            VStack(spacing: 5) {
                Text(heading)
                    .font(.system(.title, design: .rounded, weight: .heavy))
                    .minimumScaleFactor(0.72).lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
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
                timed { time in
                    HStack {
                        medal("Clear", index: 0, time: time, compact: compact)
                        medal("Target", index: 1, time: time, compact: compact)
                        medal("Clean", index: 2, time: time, compact: compact)
                    }
                    .padding(.vertical, compact ? 3 : 6)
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
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("All runs, \(record?.medals(game.course) ?? 0) of 3 stars. Best \(record?.best ?? count) moves. Target \(game.course.par).")
            PrimaryButton(label: nextLabel, systemImage: game.finale ? "flag.checkered" : "arrow.right") {
                if game.finale { game.showCourses(at: game.index) } else { play(game.index + 1) }
            }
            .accessibilityIdentifier("next")
            let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout())
            layout {
                Button("Replay") { play(game.index, resume: false) }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("replay")
                if game.course.whiteout && !game.whiteoutActive && !game.progress.options.whiteout {
                    Button("Whiteout") { play(game.index, resume: false, whiteout: true) }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(Color.mintIce)
                        .accessibilityHint("Replay with fading ice. Earn a snowflake without using Show move.")
                        .accessibilityIdentifier("whiteout")
                }
                #if DEBUG
                if !game.isPlaytesting { courseButton }
                #else
                courseButton
                #endif
            }
            .font(.headline)
            .minimumScaleFactor(0.8)
            .buttonStyle(Press())
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, compact ? 14 : 20)
        .padding(.vertical, compact ? 12 : 19)
        .iceGlass(28)
        .overlay {
            if perfect {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(.linearGradient(colors: [.sun.opacity(0.74), .sun.opacity(0.08), .clear],
                                                  startPoint: .top, endPoint: .bottom), lineWidth: 1.5)
                    .allowsHitTesting(false)
            }
        }
    }

    private var courseButton: some View {
        Button(game.finale ? "Home" : "Courses") {
            if game.finale { game.page = .home } else { game.showCourses(at: game.index) }
        }
        .frame(maxWidth: .infinity, minHeight: 44)
    }

    private var nextLabel: String {
        #if DEBUG
        if game.isPlaytesting { return game.finale ? "Playtest menu" : "Next level" }
        #endif
        if game.finale { return "View courses" }
        if game.chapterEnd { return "Explore \(game.courses[game.index + 1].chapter)" }
        return game.progress.bookmarks[game.courses[game.index + 1].id] == nil ? "Next course" : "Resume next course"
    }

    private func celebration(_ compact: Bool, time: Double) -> some View {
        let side: CGFloat = compact ? 92 : 120
        let lift = pulse(time, start: 0.02, duration: 0.42) + 0.6 * pulse(time, start: 0.44, duration: 0.35)
        let tilt = pulse(time, start: 0, duration: 0.38) - 0.7 * pulse(time, start: 0.38, duration: 0.48)
        let glow = perfect ? Color.sun : Color.lagoon
        return ZStack {
            if game.chapterEnd {
                ChapterArt(id: game.chapter.id)
                    .clipShape(.rect(cornerRadius: 17))
                    .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(Color.sun.opacity(0.7)))
            }
            Ellipse()
                .fill(.radialGradient(colors: [glow.opacity(0.36), .clear], center: .center,
                                      startRadius: 2, endRadius: side * 0.86))
                .frame(width: side * 1.8, height: side * 0.82)
                .blur(radius: 10)
            sparkles(time: time, side: side)
            Art("victory-mascot-v1")
                .frame(width: side, height: side)
                .shadow(color: .cyan.opacity(0.5), radius: 8)
                .overlay {
                    if perfect {
                        Image(systemName: "crown.fill")
                            .font(.system(size: side * 0.21, weight: .bold))
                            .foregroundStyle(.linearGradient(colors: [.white, .sun, .orange],
                                                             startPoint: .top, endPoint: .bottom))
                            .shadow(color: .polar.opacity(0.6), radius: 2, y: 1)
                            .rotationEffect(.degrees(-12))
                            .offset(x: -side * 0.08, y: -side * 0.35)
                    }
                }
                .rotationEffect(.degrees(-4 - 12 * tilt))
                .offset(y: (perfect ? 5 : 0) - 9 * lift)
        }
        .frame(maxWidth: .infinity)
        .frame(height: side)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func sparkles(time: Double, side: CGFloat) -> some View {
        let count = (game.chapterEnd || perfect) ? 12 : 8
        return ForEach(0..<count, id: \.self) { i in
            let pair = i / 2
            let bright = pair.isMultiple(of: 2)
            let flash = pulse(time, start: 0.05 + Double(i) * 0.05, duration: 0.49)
            let x = (0.48 + Double(pair) * 0.085) * side + 11 * flash
            let y = (Double((pair * 3 + i % 2) % 5) - 2) * side * 0.145
            Image(systemName: bright ? "sparkle" : "diamond.fill")
                .foregroundStyle(i.isMultiple(of: 3) ? Color.mintIce : Color.sun)
                .font(.system(size: bright ? 13 : 5, weight: .semibold))
                .shadow(color: Color.polar.opacity(0.6), radius: 2)
                .scaleEffect(1 + 0.55 * flash)
                .rotationEffect(.degrees(32 * flash))
                .offset(x: i.isMultiple(of: 2) ? -x : x, y: y - 7 * flash)
        }
    }

    private func pulse(_ time: Double, start: Double, duration: Double) -> Double {
        guard time > start, time < start + duration else { return 0 }
        return sin(.pi * (time - start) / duration)
    }

    private func medal(_ label: String, index: Int, time: Double, compact: Bool) -> some View {
        let won = earned[index]
        let size: CGFloat = compact ? 37 : 43
        let pop = won ? pulse(time, start: Self.beats[index], duration: 0.33) : 0
        return VStack(spacing: 8) {
            Group {
                if won {
                    Image(systemName: "star.fill")
                        .foregroundStyle(.linearGradient(colors: [Color(red: 1, green: 0.97, blue: 0.69), .sun, .orange],
                                                         startPoint: .top, endPoint: .bottom))
                        .shadow(color: .orange.opacity(0.8), radius: 0, y: 1.5)
                        .shadow(color: .sun.opacity(0.38 + 0.4 * pop), radius: 7 + 3 * pop)
                        .overlay(alignment: .topTrailing) {
                            Image(systemName: "sparkle")
                                .font(.system(size: 15)).foregroundStyle(.white)
                                .opacity(pop).offset(x: pop * 5, y: -pop * 5)
                        }
                } else {
                    Image(systemName: "star").foregroundStyle(Color.frost.opacity(0.62))
                }
            }
            .font(.system(size: size, weight: .bold))
            .scaleEffect(1 + 0.27 * pop)
            .offset(y: -3 * pop)
            Text(label).iceLabel().dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("result-" + label.lowercased())
        .accessibilityLabel(label + (won ? " star earned" : " star missed"))
    }
}
