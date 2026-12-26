#if DEBUG
import SwiftUI

struct PlaytestBar: View {
    @Environment(Session.self) private var game
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack(spacing: 6) {
            Button { game.page = .home } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text("Playtest")
                }
                .frame(minHeight: 44)
            }
            .accessibilityLabel("Back to playtest menu")
            .accessibilityIdentifier("test-menu")

            Spacer(minLength: 0)
            if let scene = game.practiceScene {
                Button { game.performScene() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill").font(.caption)
                        Text(scene.title)
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 34)
                    .background(Color.mintIce.opacity(0.14), in: .capsule)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .accessibilityLabel("Play " + scene.title)
                .accessibilityHint("Restores the starting position and performs the move.")
                .accessibilityIdentifier("test-run")
            } else {
                HStack(spacing: 0) {
                    step(-1)
                    Text("\(game.index + 1) / \(game.courses.count)")
                        .monospacedDigit().foregroundStyle(.white)
                        .accessibilityLabel("Level \(game.index + 1) of \(game.courses.count)")
                    step(1)
                }
            }
            Spacer(minLength: 0)

            Button("Exit") { dismiss() }
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityLabel("Exit playtest")
                .accessibilityIdentifier("test-exit-board")
        }
        .font(.system(.subheadline, design: .rounded, weight: .bold))
        .lineLimit(1).minimumScaleFactor(0.72)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .foregroundStyle(Color.mintIce)
        .padding(.leading, 16).padding(.trailing, 9)
        .background(Color.polar.opacity(0.8))
        .overlay(alignment: .bottom) { Divider() }
        .buttonStyle(Press())
        .disabled(game.gliding)
    }

    private func step(_ delta: Int) -> some View {
        let index = game.index + delta
        return Button { game.play(index, resume: false) } label: {
            Image(systemName: delta < 0 ? "chevron.left" : "chevron.right")
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .disabled(!game.courses.indices.contains(index))
        .accessibilityLabel(delta < 0 ? "Previous level" : "Next level")
        .accessibilityIdentifier(delta < 0 ? "test-previous" : "test-next")
    }
}

struct CueShortcut: View {
    @State private var showing = false

    var body: some View {
        RoundButton(symbol: "waveform", title: "Preview feedback") { showing = true }
            .accessibilityIdentifier("test-cues")
            .sheet(isPresented: $showing) {
                NavigationStack {
                    FeedbackPreview()
                        .navigationTitle("Feedback")
                        .toolbar {
                            Button("Done") { showing = false }
                                .accessibilityIdentifier("test-close-cues")
                        }
                }
                .presentationBackground(Color.polar)
                .presentationDragIndicator(.visible)
            }
    }
}
#endif
