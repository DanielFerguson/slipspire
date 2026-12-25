import SwiftUI

struct Preferences: View {
    let page: Session.Sheet
    @Environment(Session.self) private var game
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var game = game
        NavigationStack {
            List {
                if page == .settings {
                    Section("Feedback") {
                        Toggle(isOn: $game.progress.options.sound) { Label("Sound effects", systemImage: "speaker.wave.2.fill") }
                        Toggle(isOn: $game.progress.options.haptics) { Label("Haptics", systemImage: "waveform") }
                        Toggle(isOn: $game.progress.options.reducedMotion) { Label("Reduce motion", systemImage: "figure.walk.motion") }
                    }
                    Section("Controls") {
                        Toggle(isOn: $game.progress.options.showArrows) { Label("Direction buttons", systemImage: "dpad.fill") }
                        Picker("Swipe sensitivity", selection: $game.progress.options.sensitivity) {
                            ForEach(Sensitivity.allCases, id: \.self) { value in
                                Text(value.rawValue.capitalized).tag(value)
                            }
                        }
                    }
                    Section {
                        NavigationLink {
                            instructions.navigationTitle("How to play")
                        } label: { Label("How to play", systemImage: "questionmark.circle") }
                    } footer: {
                        Text("Progress is saved on this iPhone. No sign-in or connection is needed.")
                    }
                    if game.page == .game {
                        Section {
                            Button("Start a fresh attempt") {
                                game.play(game.index)
                                dismiss()
                            }
                        } footer: {
                            Text("Return to the start with a new chance at the clean star.")
                        }
                    }
                } else {
                    rules
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.polar)
            .navigationTitle(page == .settings ? "Settings" : "How to play")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .tint(Color.mintIce)
        .fontDesign(.rounded)
    }

    private var instructions: some View {
        List { rules }.scrollContentBackground(.hidden).background(Color.polar)
    }

    @ViewBuilder private var rules: some View {
        Section {
            rule("player-token-v1", "Swipe to glide", "Drag up, down, left or right. Hold to preview where you’ll land. Release to slide.")
            rule("blocker-stone-v1", "Use the crystals", "You’ll stop just before a crystal or wall. Use them to line up the next move.")
            rule("goal-beacon-v1", "Reach the beacon", "Glide through the green beacon to finish, even if there’s ice beyond it.")
        }
        Section("Three stars per course") {
            Label("Clear the course.", systemImage: "star.fill")
            Label("Match or beat the target.", systemImage: "star.fill")
            Label("Finish without undo or restart.", systemImage: "star.fill")
        }
        .tint(Color.sun)
        Section {
            Text("Each star stays earned. Hints are free. If swipes are tricky, turn on direction buttons in Settings.")
                .foregroundStyle(Color.frost)
        }
    }

    private func rule(_ image: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 14) {
            Art(image).frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(Color.frost).fixedSize(horizontal: false, vertical: true)
            }
        }.padding(.vertical, 8)
    }
}
