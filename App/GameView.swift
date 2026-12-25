import SwiftUI

struct GameView: View {
    @Environment(Session.self) private var game
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    private var arrows: Bool { game.progress.options.showArrows || voiceOver }
    private var instruction: String {
        if let notice = game.notice { return notice }
        if game.index == 0 && game.run.count == 0 {
            return arrows ? "Move right to the green beacon." : "Swipe right to the green beacon."
        }
        if game.run.count == 0 { return game.course.hint }
        return game.run.clean ? "Hold a swipe to preview your path." : "Reach the beacon to clear this course."
    }

    var body: some View {
        ZStack {
            GeometryReader { proxy in
                let compact = proxy.size.height < 680
                VStack(spacing: compact ? 9 : 16) {
                    title
                    stats
                    Board().id(game.index)
                    VStack(spacing: compact ? 9 : 14) {
                        Text(instruction)
                            .font(.system(size: compact ? 15 : 17, weight: .semibold, design: .rounded))
                            .foregroundStyle(game.blocked == nil ? Color.frost : Color(red: 1, green: 0.73, blue: 0.8))
                            .lineLimit(2).minimumScaleFactor(0.8)
                            .multilineTextAlignment(.center)
                            .frame(height: compact ? 38 : 48)
                            .padding(.horizontal, 6)
                        if arrows {
                            HStack(spacing: 14) {
                                ForEach([Direction.left, .up, .down, .right], id: \.self) { d in
                                    RoundButton(symbol: "arrow." + d.rawValue, title: "Glide " + d.rawValue) {
                                        game.move(d)
                                    }
                                }
                            }
                            .disabled(!game.controlsEnabled)
                        }
                        HStack(spacing: 10) {
                            dock("Undo", "arrow.uturn.backward", action: game.undo)
                                .disabled(game.run.count == 0)
                            dock("Hint", "lightbulb.fill", action: game.hint)
                            dock("Restart", "arrow.clockwise", action: game.restart)
                                .disabled(game.run.count == 0)
                        }
                        .disabled(!game.controlsEnabled)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 9)
                .padding(.bottom, compact ? 10 : 20)
            }
            .accessibilityHidden(game.resultVisible)
            .allowsHitTesting(!game.resultVisible)

            if game.resultVisible {
                Results()
                    .transition(game.reduced ? .identity : .opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(game.reduced ? nil : .easeOut(duration: 0.25), value: game.resultVisible)
    }

    private var title: some View {
        HStack(spacing: 8) {
            RoundButton(symbol: "house.fill", title: "Home") { game.page = .home }
            VStack(spacing: 4) {
                Text("Foundation  ·  \(String(format: "%02d", game.index + 1)) / \(game.courses.count)").iceLabel()
                Text(game.course.name).font(.system(size: 26, weight: .heavy, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.62)
            }
            .frame(maxWidth: .infinity)
            RoundButton(symbol: "gearshape.fill", title: "Settings") { game.sheet = .settings }
        }
        .disabled(game.gliding)
    }

    private var stats: some View {
        HStack(spacing: 0) {
            stat("Moves", "\(game.run.count)", active: true)
            divider
            stat("Target", "\(game.course.par)")
            divider
            stat("Best", game.progress.records[game.course.id].map { "\($0.best)" } ?? "–")
        }
        .padding(.vertical, 10)
        .iceGlass()
    }

    private var divider: some View {
        Rectangle().fill(.white.opacity(0.15)).frame(width: 1, height: 31)
    }

    private func stat(_ title: String, _ value: String, active: Bool = false) -> some View {
        VStack(spacing: 2) {
            Text(title).iceLabel()
            Text(value).font(.system(size: 24, weight: .heavy, design: .rounded)).monospacedDigit()
                .foregroundStyle(active ? Color.mintIce : .white)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func dock(_ name: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(name == "Hint" ? Color.sun : .mintIce)
                Text(name).font(.system(size: 14, weight: .bold, design: .rounded))
            }
            .frame(maxWidth: .infinity, minHeight: 68)
            .iceGlass()
        }
        .buttonStyle(Press())
        .accessibilityLabel(name)
    }
}

struct Results: View {
    @Environment(Session.self) private var game

    var body: some View {
        let last = game.index == game.courses.count - 1
        let count = game.run.count
        let best = game.progress.records[game.course.id]?.best ?? count
        ZStack {
            Color.polar.opacity(0.86).ignoresSafeArea()
            VStack(spacing: 18) {
                Art("victory-mascot-v1").frame(width: 105, height: 105)
                    .shadow(color: .cyan.opacity(0.42), radius: 16)
                VStack(spacing: 6) {
                    Text(last ? "Foundation complete!" : "Course cleared!")
                        .font(.system(size: 32, weight: .heavy, design: .rounded))
                        .minimumScaleFactor(0.7).lineLimit(1)
                    Text("\(game.course.name) in \(count) \(count == 1 ? "move" : "moves")")
                        .font(.headline).foregroundStyle(Color.frost)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                HStack {
                    medal("Clear", earned: true)
                    medal("Target", earned: count <= game.course.par)
                    medal("Clean", earned: game.run.clean)
                }
                Text("Best \(best)    ·    Target \(game.course.par)")
                    .font(.headline).foregroundStyle(Color.mintIce)
                PrimaryButton(label: last ? "View all courses" : "Next course", systemImage: last ? "square.grid.2x2.fill" : "arrow.right") {
                    if last { game.page = .courses } else { game.play(game.index + 1) }
                }
                HStack {
                    Button("Replay") { game.play(game.index) }.frame(maxWidth: .infinity, minHeight: 44)
                    Button(last ? "Home" : "Courses") { game.page = last ? .home : .courses }
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .font(.headline)
                .buttonStyle(Press())
            }
            .padding(22)
            .iceGlass(28)
            .padding(.horizontal, 21)
        }
        .accessibilityAddTraits(.isModal)
    }

    private func medal(_ label: String, earned: Bool) -> some View {
        VStack(spacing: 9) {
            Image(systemName: earned ? "star.fill" : "star")
                .foregroundStyle(earned ? Color.sun : Color.frost.opacity(0.42))
                .font(.system(size: 38, weight: .bold))
                .shadow(color: earned ? .sun.opacity(0.36) : .clear, radius: 7)
            Text(label).iceLabel()
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label + (earned ? " earned" : " missed"))
    }
}
