import SwiftUI

struct GameView: View {
    @Environment(Session.self) private var game
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var type
    @State private var fullInstruction = false
    @State private var nextLandscape: String?
    @State private var changingCourse = false
    @Environment(\.accessibilityReduceMotion) private var systemReduced
    private var reduced: Bool { systemReduced || game.reduced }

    private var arrows: Bool { game.progress.options.showArrows || voiceOver }
    private var instruction: String {
        if game.run.won { return "Beacon reached!" }
        if let notice = game.notice { return notice }
        if arrows && game.index == 0 && game.run.count == 0 { return "Move right to the beacon." }
        return game.run.instruction
    }

    private var hintTitle: String {
        switch game.help {
        case .hidden: "Clue"
        case .clue: "Show move"
        case .move: "Hide"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            #if DEBUG
            if game.isPlaytesting { PlaytestBar() }
            #endif
            stage
        }
        .onChange(of: phase) { if phase != .active { game.cancelQueuedSwipe() } }
        .allowsHitTesting(!changingCourse)
        .accessibilityHidden(changingCourse || game.sheet != nil)
        .sheet(isPresented: $fullInstruction) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text(instruction).font(.title2.bold())
                        if game.help == .clue { Text("Show move ends Solo for this attempt. All three stars stay available.") }
                        Text("\(game.run.count) moves. Target \(game.course.par).")
                        Text(game.run.clean ? "Clean star available." : "Start again for a Clean star.")
                    }.padding()
                }
                .navigationTitle(game.course.name)
                .toolbar { Button("Done") { fullInstruction = false } }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var stage: some View {
        ZStack {
            if game.resultVisible {
                Results(onPlay: advance)
                    .id(game.attemptID)
                    .zIndex(1)
                    .transition(reduced ? .identity : .asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.96)), removal: .identity))
            } else {
                playfield
                    .transition(reduced ? .identity : .opacity)
                    .zIndex(0)
            }
            if let nextLandscape {
                Aurora(home: false, region: nextLandscape)
                    .allowsHitTesting(false)
                    .zIndex(2)
                    .transition(.asymmetric(insertion: .opacity, removal: .opacity.combined(with: .scale(scale: 1.045))))
            }
        }
        .animation(reduced || !game.resultVisible ? nil : .easeOut(duration: 0.2), value: game.resultVisible)
    }

    private var playfield: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 700
            let spacing: CGFloat = compact ? 8 : 14
            VStack(spacing: spacing) {
                title
                stats
                Board().id(game.index)
                instructionView(compact: compact).disabled(game.gliding)
                if arrows {
                    HStack(spacing: 14) {
                        ForEach([Direction.left, .up, .down, .right], id: \.self) { d in
                            RoundButton(symbol: "arrow." + d.rawValue, title: "Glide " + d.rawValue) {
                                game.move(d)
                            }.accessibilityIdentifier("glide-" + d.rawValue)
                        }
                    }
                    .disabled(!game.controlsEnabled)
                }
                HStack(spacing: 9) {
                    dock("Undo", "arrow.uturn.backward", id: "undo", compact: compact, action: game.undo)
                        .disabled(game.run.count == 0)
                    dock(hintTitle, game.help == .clue ? "eye.fill" : "lightbulb.fill", id: "hint",
                         compact: compact, action: game.hint)
                        .accessibilityHint(game.help == .clue ? "Shows a move and ends Solo for this attempt." : "")
                    dock("Restart", "arrow.clockwise", id: "restart", compact: compact, action: game.restart)
                        .disabled(!game.canRestart && !game.whiteoutActive)
                }
                .disabled(!game.controlsEnabled)
            }
            .padding(.horizontal, compact ? 12 : 16)
            .padding(.top, 9)
            .padding(.bottom, compact ? 9 : 17)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    // Keep the completed run intact until the incoming sky fully covers it.
    // Using animation completion also handles slow frames and interruption.
    private func advance(to index: Int, resume: Bool, whiteout: Bool?) {
        guard !changingCourse, game.resultVisible else { return }
        if reduced {
            game.play(index, resume: resume, whiteout: whiteout)
            return
        }
        changingCourse = true
        withAnimation(.easeIn(duration: 0.145), completionCriteria: .removed) {
            nextLandscape = game.courses[index].chapterID
        } completion: {
            var immediate = Transaction(animation: nil)
            immediate.disablesAnimations = true
            withTransaction(immediate) {
                game.play(index, resume: resume, whiteout: whiteout)
                // The new board can receive the first swipe while the
                // decorative sky fades. The old result can no longer act.
                changingCourse = false
            }
            withAnimation(.easeOut(duration: 0.23)) { nextLandscape = nil }
        }
    }

    private func instructionView(compact: Bool) -> some View {
        Button { fullInstruction = true } label: {
            HStack(spacing: 7) {
                if game.help != .hidden {
                    Image(systemName: game.help == .clue ? "lightbulb.fill" : "eye.fill")
                        .foregroundStyle(Color.sun)
                }
                VStack(spacing: 2) {
                    Text(instruction)
                    .font(.system(compact ? .subheadline : .callout, design: .rounded, weight: .semibold))
                    .foregroundStyle(game.blocked == nil ? Color.frost : Color(red: 1, green: 0.73, blue: 0.8))
                    .lineLimit(type.isAccessibilitySize ? 3 : 2).minimumScaleFactor(0.77)
                    .multilineTextAlignment(.center)
                    if game.help == .clue && !game.run.assisted {
                        Text("Show move ends Solo for this run.")
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(Color.sun).lineLimit(1).minimumScaleFactor(0.75)
                    }
                }
                if type.isAccessibilitySize { Image(systemName: "text.magnifyingglass") }
            }
            .frame(maxWidth: .infinity)
            .shadow(color: .polar, radius: 3)
            .frame(height: type.isAccessibilitySize ? 92 : (compact ? 58 : 62))
            .padding(.horizontal, 4)
        }
        .buttonStyle(Press())
        .accessibilityHint("Read the course tip in large type")
    }

    private var homeButton: some View {
        RoundButton(symbol: "house.fill", title: "Home") { game.page = .home }
            .accessibilityIdentifier("home")
    }

    private var title: some View {
        HStack(spacing: 8) {
            #if DEBUG
            if game.isPlaytesting { CueShortcut() } else { homeButton }
            #else
            homeButton
            #endif
            VStack(spacing: 3) {
                let chapter = game.chapter
                Text("\(chapter.title)  ·  \(game.index - chapter.range.lowerBound + 1) / \(chapter.range.count)")
                    .iceLabel()
                Text(game.course.name).font(.system(.title2, design: .rounded, weight: .heavy))
                    .lineLimit(1).minimumScaleFactor(0.55)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            RoundButton(symbol: "gearshape.fill", title: "Settings") { game.sheet = .settings }
                .accessibilityIdentifier("settings")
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
            divider
            VStack(spacing: 4) {
                Text("Clean").iceLabel()
                Image(systemName: game.run.clean ? "star.fill" : "star.slash")
                    .font(.system(.title3, weight: .bold))
                    .foregroundStyle(game.run.clean ? Color.sun : Color.frost.opacity(0.8))
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier("clean")
            .accessibilityLabel("Clean star")
            .accessibilityValue(game.run.clean ? "Available" : "Missed")
        }
        .padding(.vertical, 9)
        .iceGlass()
    }

    private var divider: some View {
        Rectangle().fill(.white.opacity(0.15)).frame(width: 1, height: 30)
    }

    private func stat(_ title: String, _ value: String, active: Bool = false) -> some View {
        VStack(spacing: 2) {
            Text(title).iceLabel()
            Text(value).font(.system(.title2, design: .rounded, weight: .heavy)).monospacedDigit()
                .foregroundStyle(active ? Color.mintIce : .white)
                .contentTransition(reduced ? .identity : .numericText())
                .animation(reduced ? nil : .easeOut(duration: 0.18), value: value)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier(title.lowercased())
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }

    private func dock(_ name: String, _ symbol: String, id: String, compact: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(id == "hint" ? Color.sun : .mintIce)
                Text(name).font(.system(.subheadline, design: .rounded, weight: .bold))
                    .lineLimit(1).minimumScaleFactor(0.69).padding(.horizontal, 3)
            }
            .frame(maxWidth: .infinity, minHeight: compact ? 60 : 69)
            .iceGlass()
            .overlay(alignment: .topTrailing) {
                if id == "hint" && game.help == .clue && !game.run.assisted {
                    SoloMark(size: 12).foregroundStyle(Color.sun).padding(7)
                }
            }
        }
        .buttonStyle(Press())
        .accessibilityLabel(name)
        .accessibilityIdentifier(id)
    }
}
