import SwiftUI

struct Preferences: View {
    let page: Session.Sheet
    @Environment(Session.self) private var game
    @Environment(\.dismiss) private var dismiss

    private var title: String {
        switch page {
        case .settings: "Settings"
        case .instructions: "How to play"
        case .progress: "Your climb"
        }
    }

    private var settingsFooter: String {
        #if DEBUG
        if game.isPlaytesting { return "Playtest settings are discarded when you exit." }
        #endif
        return "Each course saves its own place on this iPhone. You can play offline."
    }

    var body: some View {
        @Bindable var game = game
        NavigationStack {
            List {
                switch page {
                case .settings:
                    #if DEBUG
                    if !game.isPlaytesting {
                        Section { PlaytestEntry() }
                    }
                    #endif
                    Section("Feedback") {
                        Toggle(isOn: $game.progress.options.sound) { Label("Sound effects", systemImage: "speaker.wave.2.fill") }
                        Toggle(isOn: $game.progress.options.haptics) { Label("Haptics", systemImage: "waveform") }
                        Toggle(isOn: $game.progress.options.reducedMotion) { Label("Reduce motion", systemImage: "figure.walk.motion") }
                            .accessibilityIdentifier("motion")
                    }
                    Section("Controls") {
                        Toggle(isOn: $game.progress.options.showArrows) { Label("Direction buttons", systemImage: "dpad.fill") }
                            .accessibilityIdentifier("arrows")
                        Picker("Swipe sensitivity", selection: $game.progress.options.sensitivity) {
                            ForEach(Sensitivity.allCases, id: \.self) { value in
                                Text(value.rawValue.capitalized).tag(value)
                            }
                        }
                    }
                    Section {
                        Toggle(isOn: $game.progress.options.whiteout) { Label("Whiteout replays", systemImage: "snowflake") }
                        if game.page == .game && game.run.whiteout != game.wantsWhiteout {
                            Button("Restart with new setting") {
                                game.play(game.index, resume: false)
                                dismiss()
                            }
                        }
                    } footer: {
                        Text("On fresh replays of courses marked with a snowflake, the ice fades after a short look. Finish without Show move for a gold snowflake.")
                    }
                    Section {
                        NavigationLink {
                            List { rules }.scrollContentBackground(.hidden).background(Color.polar).navigationTitle("How to play")
                        } label: { Label("How to play", systemImage: "questionmark.circle") }
                        Link(destination: URL(string: "https://danferg.com/slipspire/support")!) {
                            Label("Slipspire support", systemImage: "envelope")
                        }
                        .accessibilityIdentifier("support-link")
                        Link(destination: URL(string: "https://danferg.com/slipspire/privacy")!) {
                            Label("Privacy policy", systemImage: "hand.raised")
                        }
                        .accessibilityIdentifier("privacy-link")
                    } footer: {
                        HStack {
                            Art("settings-mascot-v1").frame(width: 50, height: 50)
                            Text(settingsFooter)
                        }
                    }
                case .instructions: rules
                case .progress: achievements
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.polar)
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("done") }
            }
        }
        .tint(Color.mintIce)
        .fontDesign(.rounded)
    }

    @ViewBuilder private var achievements: some View {
        let records = game.progress.records
        Section {
            tally("Courses", "flag.checkered", game.cleared, game.courses.count)
            tally("Stars", "star.fill", game.stars, game.courses.count * 3)
            tally("Solo", "feather", records.values.filter(\.unassisted).count, game.courses.count)
            tally("Whiteout", "snowflake", records.values.filter(\.whiteout).count, game.courses.filter(\.whiteout).count)
        }
        Section("By chapter") {
            ForEach(game.chapters) { item in
                let total = item.range.reduce(0) { count, index in
                    let course = game.courses[index]
                    return count + (records[course.id]?.medals(course) ?? 0)
                }
                Button {
                    game.showCourses(at: item.range.lowerBound)
                    dismiss()
                } label: {
                    HStack(spacing: 10) {
                        ChapterArt(id: item.id).frame(width: 48, height: 44).clipShape(.rect(cornerRadius: 10))
                        Text(item.title).font(.headline).foregroundStyle(.white)
                        Spacer()
                        Image(systemName: "star.fill").foregroundStyle(Color.sun).font(.caption)
                        Text("\(total)/\(item.range.count * 3)").monospacedDigit()
                    }
                }
            }
        }
        stars
    }

    private func tally(_ title: String, _ symbol: String, _ value: Int, _ total: Int) -> some View {
        VStack(spacing: 9) {
            HStack {
                Label { Text(title) } icon: {
                    if symbol == "feather" { SoloMark(size: 21) } else { Image(systemName: symbol) }
                }
                Spacer()
                Text("\(value) / \(total)").font(.headline).monospacedDigit()
            }
            ProgressView(value: Double(value), total: Double(total)).accessibilityHidden(true)
        }
        .padding(.vertical, 4)
        .tint(title == "Stars" ? Color.sun : Color.mintIce)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var rules: some View {
        Section {
            rule("tutorial-mascot-v1", "Swipe to glide", "Swipe up, down, left or right. The skater looks where you aim. Lift to glide or slide back to cancel. Swipe again as you approach a stop to line up the next move.")
            rule("blocker-stone-v1", "Use the crystals", "Stop just before a crystal or wall. Use it to line up the next move.")
            rule("goal-beacon-v1", "Reach the beacon", "Glide through the mint beacon to finish, even when there’s ice beyond it.")
        }
        Section {
            Text("You can use direction buttons instead of swiping. Turn them on in Settings. VoiceOver turns them on automatically.")
        }
        stars
        Section("On the mountain") {
            rule("powder-surface-v1", "Powder", "You stop on the snow. Your next glide leaves it normally.")
            rule("ridge-v1", "Ridges", "Cross in the direction of the chevron. The raised face blocks the other way.")
            rule("current-v1", "Currents", "The wind turns you along the arrow. One swipe still counts as one move.")
            rule("movable-block-v1", "Shifting blocks", "Hit a block with room behind it. You take its place while it slides to the next obstacle.")
            rule("fragile-cracked-v1", "Fracture", "Fresh ice cracks after a glide. Crossing a crack breaks the ice and starts a fresh attempt.")
            rule("pressure-off-v1", "Pressure plates", "Land on a plate to hold its gate open for the next glide.")
            rule("toggle-off-v1", "Levers", "Each crossing switches the matching gate between open and shut.")
            rule("rune-v1", "Runes", "Collect every rune to open the beacon. You can pass through it while it’s sealed.")
        }
    }

    @ViewBuilder private var stars: some View {
        Section("Three stars per course") {
            Label("Clear the course.", systemImage: "star.fill")
            Label("Match the target, the fewest possible moves.", systemImage: "star.fill")
            Label("Finish a clean run without Undo. Restart gives you a fresh chance.", systemImage: "star.fill")
            Text("Stars stay earned across replays. You can use Clue and Show move for all three.")
                .foregroundStyle(Color.frost)
        }.tint(Color.sun)
        Section("Extra challenges") {
            Label { Text("Earn a Solo feather by finishing without Show move. Clues are free.") } icon: { SoloMark(size: 21) }
            Label("Turn on Whiteout in Settings. Replay a snowflake course and solve it in the fog without Show move.", systemImage: "snowflake")
        }
    }

    private func rule(_ image: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 14) {
            Art(image).frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(Color.frost).fixedSize(horizontal: false, vertical: true)
            }
        }.padding(.vertical, 8)
    }
}
