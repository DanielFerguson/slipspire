#if DEBUG
import SwiftUI

struct FeedbackPreview: View {
    @Environment(Session.self) private var game
    @Environment(\.dynamicTypeSize) private var type

    private var sound: Bool { game.progress.options.sound }
    private var haptics: Bool { game.progress.options.haptics }
    private var loading: Bool { sound && !game.previewSoundsReady }

    var body: some View {
        VStack(spacing: 0) {
            // Keep the switches within reach while comparing cues. At
            // accessibility sizes let them scroll away to leave room to read.
            if !type.isAccessibilitySize {
                controls
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    if type.isAccessibilitySize { controls }
                    ForEach(CueGroup.allCases, id: \.self) { group in
                        section(group)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 24)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .fontDesign(.rounded)
        .foregroundStyle(.white)
        .tint(Color.lagoon)
        .background(Color.polar.ignoresSafeArea())
    }

    private var controls: some View {
        @Bindable var game = game
        let layout = type >= .xxLarge ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 18))
        return VStack(alignment: .leading, spacing: 8) {
            layout {
                Toggle("Sound", isOn: $game.progress.options.sound)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("feedback-sound")
                Toggle("Haptics", isOn: $game.progress.options.haptics)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("feedback-haptics")
            }
            .font(.headline)
            .toggleStyle(.switch)
            Text(status)
                .font(.footnote)
                .foregroundStyle(Color.frost)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 12)
        .iceGlass()
    }

    private var status: String {
        if loading { return "Preparing sounds…" }
        if !sound && !haptics { return "Turn on Sound or Haptics to try a cue." }
        #if targetEnvironment(simulator)
        if haptics { return "Use an iPhone to feel haptics. Simulator plays sound only." }
        #endif
        if !sound { return "Glide and Wind have no haptic response." }
        return "Tap a cue to try it. Silent mode mutes sound."
    }

    private func section(_ group: CueGroup) -> some View {
        let cues = Feedback.Cue.allCases.filter { $0.preview.group == group }
        return VStack(alignment: .leading, spacing: 8) {
            Text(group.rawValue)
                .iceLabel()
                .padding(.leading, 6)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(cues, id: \.self) { cue in
                    if cue != cues.first {
                        Divider().overlay(Color.frost.opacity(0.18)).padding(.horizontal, 14)
                    }
                    row(cue)
                }
            }
            .iceGlass()
        }
    }

    private func row(_ cue: Feedback.Cue) -> some View {
        let info = cue.preview
        let details = Feedback.previewDetails(cue)
        let touch = details.haptic != nil && haptics
        let enabled = !loading && !game.gliding && (sound || touch)
        let audioLabel = sound ? "Sound, \(details.milliseconds) milliseconds" : "Sound off"
        let touchLabel = details.haptic.map { touch ? $0 : "\($0), haptics off" } ?? "Sound only"
        return Button {
            // Play only in direct response to a tap. Never queue a preview
            // while the players are warming up or the lab is disappearing.
            game.previewFeedback(cue)
        } label: {
            HStack(spacing: 12) {
                if !type.isAccessibilitySize {
                    Image(systemName: info.symbol)
                        .font(.system(size: 20, weight: .semibold))
                        .frame(width: 28)
                        .foregroundStyle(info.group == .awards ? Color.sun : Color.mintIce)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(info.name).font(.headline)
                    let duration = Label("\(details.milliseconds) ms",
                                         systemImage: sound ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .monospacedDigit()
                        .strikethrough(!sound)
                    let response = Group {
                        if let haptic = details.haptic {
                            Label(haptic, systemImage: "hand.tap.fill").strikethrough(!touch)
                        } else { Text("Sound only") }
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { duration; response }.fixedSize()
                        VStack(alignment: .leading, spacing: 3) { duration; response }
                    }
                    .font(.footnote)
                    .foregroundStyle(Color.frost)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: enabled ? "play.circle.fill" : "minus.circle")
                    .font(.system(size: 29))
                    .foregroundStyle(enabled ? Color.mintIce : Color.frost)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(Press())
        .disabled(!enabled)
        .accessibilityIdentifier("cue-" + String(describing: cue))
        .accessibilityLabel(info.name)
        .accessibilityValue("\(audioLabel). \(touchLabel).")
        .accessibilityHint(enabled ? "Play this cue" : status)
    }
}

private enum CueGroup: String, CaseIterable {
    case movement = "Movement", terrain = "Terrain", awards = "Finishes and stars"
}

private extension Feedback.Cue {
    var preview: (group: CueGroup, name: String, symbol: String) {
        switch self {
        case .glide: (.movement, "Glide", "arrow.right")
        case .landing: (.movement, "Landing", "arrow.down.to.line")
        case .blocked: (.movement, "Blocked swipe", "nosign")
        case .undo: (.movement, "Undo or restart", "arrow.uturn.backward")
        case .unlock: (.terrain, "Rune or gate", "lock.open.fill")
        case .fall: (.terrain, "Fall", "arrow.down.circle")
        case .powder: (.terrain, "Powder", "snowflake")
        case .crack: (.terrain, "Cracking ice", "bolt.fill")
        case .wind: (.terrain, "Wind", "wind")
        case .crystal: (.terrain, "Crystal", "diamond.fill")
        case .block: (.terrain, "Sliding block", "cube.fill")
        case .win: (.awards, "Course clear", "flag.checkered")
        case .summit: (.awards, "Chapter finish", "mountain.2.fill")
        case .clear: (.awards, "Clear star", "star.fill")
        case .target: (.awards, "Target star", "scope")
        case .clean: (.awards, "Clean star", "sparkles")
        }
    }
}
#endif
