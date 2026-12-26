import UIKit
import AVFAudio
#if DEBUG
import Observation
#endif

@MainActor
#if DEBUG
@Observable
#endif
final class Feedback {
    enum Cue: CaseIterable, Sendable {
        case glide, undo, blocked, win, summit, landing, unlock, fall
        case clear, target, clean, powder, crack, wind, crystal, block
    }

    private var sounds: [Cue: AVAudioPlayer] = [:]
    private let selection = UISelectionFeedbackGenerator()
    private let notification = UINotificationFeedbackGenerator()
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)

    private enum Touch {
        case prepare, none, success, selection
        case soft(CGFloat), rigid(CGFloat)
    }

    private static func touch(_ cue: Cue) -> Touch {
        switch cue {
        case .glide: .prepare
        case .win, .summit: .success
        case .landing: .soft(0.50)
        case .powder: .soft(0.29)
        case .block, .fall: .rigid(0.90)
        case .blocked, .crack, .crystal: .rigid(0.57)
        case .wind: .none
        case .undo, .unlock, .clear, .target, .clean: .selection
        }
    }

    #if DEBUG
    var previewSoundsReady: Bool { sounds.count == Cue.allCases.count }

    // The lab reports the same parameters used by the player. Preparing
    // the soft generator as a glide starts doesn't produce an impact.
    static func previewDetails(_ cue: Cue) -> (milliseconds: Int, haptic: String?) {
        let label: String? = switch touch(cue) {
        case .prepare, .none: nil
        case .success: "Success notification"
        case .selection: "Selection"
        case .soft(let strength): "Soft impact \(Int((strength * 100).rounded()))%"
        case .rigid(let strength): "Rigid impact \(Int((strength * 100).rounded()))%"
        }
        return (Int((parameters(cue).seconds * 1000).rounded()), label)
    }
    #endif

    func prepare() async {
        guard sounds.count != Cue.allCases.count else { return }
        let players = await Self.makePlayers()
        guard !Task.isCancelled else { return }
        sounds = players
    }

    // Both initialising a player and activating its audio route can block.
    // Transfer the finished players to the main actor exactly once.
    @concurrent private static func makePlayers() async -> sending [Cue: AVAudioPlayer] {
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        var players: [Cue: AVAudioPlayer] = [:]
        for cue in Cue.allCases {
            guard !Task.isCancelled else { break }
            if let player = try? AVAudioPlayer(data: effect(cue)) {
                player.prepareToPlay()
                players[cue] = player
            }
        }
        return players
    }

    func play(_ cue: Cue, options: Options) {
        if options.haptics {
            switch Self.touch(cue) {
            case .prepare: soft.prepare()
            case .success: notification.notificationOccurred(.success)
            case .soft(let strength): soft.impactOccurred(intensity: strength)
            case .rigid(let strength): rigid.impactOccurred(intensity: strength)
            case .none: break
            case .selection: selection.selectionChanged()
            }
        }
        guard options.sound else { return }
        sounds[cue]?.currentTime = 0
        sounds[cue]?.play()
    }

    nonisolated private static func parameters(_ cue: Cue) -> (start: Double, end: Double, seconds: Double) {
        switch cue {
        case .glide: (340, 520, 0.11)
        case .wind: (545, 830, 0.135)
        case .powder: (225, 104, 0.13)
        case .block: (180, 62, 0.15)
        case .crack: (1240, 760, 0.065)
        case .crystal: (1030, 920, 0.15)
        case .clear: (1100, 1370, 0.095)
        case .target: (1230, 1540, 0.105)
        case .clean: (1470, 1780, 0.145)
        case .landing: (260, 115, 0.05)
        case .summit: (480, 1220, 0.46)
        case .unlock: (740, 1020, 0.16)
        case .fall: (255, 62, 0.25)
        case .blocked: (155, 105, 0.105)
        case .undo: (390, 265, 0.09)
        case .win: (560, 980, 0.28)
        }
    }

    // Short non-musical cues. Bake once off the display thread so the first
    // gesture doesn't have to synthesize or prepare any samples.
    nonisolated static func effect(_ cue: Cue) -> Data {
        let (start, end, seconds) = parameters(cue)
        let rate = 22_050
        let frames = Int(Double(rate) * seconds)
        var data = Data()
        func write<T: FixedWidthInteger>(_ value: T) {
            var sample = value.littleEndian
            withUnsafeBytes(of: &sample) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8)
        write(UInt32(36 + frames * 2))
        data.append(contentsOf: "WAVEfmt ".utf8)
        write(UInt32(16))
        write(UInt16(1))
        write(UInt16(1))
        write(UInt32(rate))
        write(UInt32(rate * 2))
        write(UInt16(2))
        write(UInt16(16))
        data.append(contentsOf: "data".utf8)
        write(UInt32(frames * 2))
        var phase = 0.0
        var seed: UInt32 = 31
        var air = 0.0
        let noise: Double = switch cue {
        case .wind, .powder, .glide: 0.88
        case .crack: 0.57
        case .block, .blocked: 0.21
        default: 0
        }
        let percussive = [.clear, .target, .clean, .crack, .block, .crystal].contains(cue)
        for i in 0..<frames {
            let fraction = Double(i) / Double(frames)
            phase += 2 * Double.pi * (start + (end - start) * fraction) / Double(rate)
            seed = seed &* 1664525 &+ 1013904223
            let hiss = Double(seed) / Double(UInt32.max) * 2 - 1
            air += (hiss - air) * (cue == .crack ? 0.89 : 0.23)
            let sound = (1 - noise) * sin(phase) + noise * air
            let envelope = percussive ? min(1, fraction * 25) * pow(1 - fraction, 2) : sin(.pi * fraction)
            write(Int16((cue == .landing ? 1500.0 : 3500.0) * sound * envelope))
        }
        return data
    }
}
