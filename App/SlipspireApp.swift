import SwiftUI
import Observation
import AVFAudio

@main
struct SlipspireApp: App {
    @State private var session = Session.load()

    var body: some Scene {
        WindowGroup {
            if let session {
                RootView()
                    .environment(session)
                    .preferredColorScheme(.dark)
            } else {
                ContentUnavailableView("Courses unavailable", systemImage: "snowflake",
                    description: Text("Slipspire couldn’t read the Foundation courses. Please reinstall this build."))
            }
        }
    }
}

@MainActor @Observable
final class Session {
    enum Page { case home, courses, game }
    enum Sheet: String, Identifiable {
        case settings, instructions
        var id: String { rawValue }
    }

    let courses: [Course]
    private let store: ProgressStore?
    private let feedback = Feedback()
    var progress: Progress {
        didSet { store?.write(progress) }
    }
    var page = Page.home
    var sheet: Sheet?
    private(set) var index = 0
    private(set) var run: Attempt
    private(set) var gliding = false
    private(set) var duration = 0.0
    private(set) var resultVisible = false
    private(set) var suggestion: Direction?
    private(set) var notice: String?
    private(set) var blocked: Direction?

    static func load() -> Session? {
        let url = Bundle.main.bundleURL.appendingPathComponent("Courses")
        guard let courses = try? Campaign.read(url) else { return nil }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-freshUITest") {
            return Session(courses: courses, store: nil)
        }
        #endif
        return Session(courses: courses, store: ProgressStore(defaults: .standard))
    }

    init(courses: [Course], store: ProgressStore?) {
        self.courses = courses
        self.store = store
        progress = store?.load() ?? Progress()
        run = Attempt(courses[0])
    }

    var course: Course { run.course }
    var cleared: Int { progress.firstUncleared(in: courses) }
    var stars: Int { courses.reduce(0) { $0 + (progress.records[$1.id]?.medals($1) ?? 0) } }
    var nextIndex: Int { progress.resume(in: courses)?.0 ?? min(cleared, courses.count - 1) }
    var allClear: Bool { cleared == courses.count }
    var reduced: Bool { progress.options.reducedMotion || UIAccessibility.isReduceMotionEnabled }
    var controlsEnabled: Bool { page == .game && !gliding && !run.won && sheet == nil }

    func play(_ i: Int, resume: Bool = false) {
        guard !gliding, courses.indices.contains(i), i <= cleared else { return }
        clearNotice()
        duration = 0
        index = i
        if resume, let (savedIndex, saved) = progress.resume(in: courses), savedIndex == i {
            run = saved
        } else {
            run = Attempt(courses[i])
        }
        progress.save(run)
        resultVisible = false
        page = .game
    }

    func clearNotice() {
        suggestion = nil
        blocked = nil
        notice = nil
    }

    func hint() {
        guard controlsEnabled else { return }
        clearNotice()
        if let route = course.solution(from: run.position), let first = route.first {
            suggestion = first
            notice = "Swipe \(first.rawValue). \(route.count) \(route.count == 1 ? "move" : "moves") to the beacon."
        } else {
            notice = "No route from here. Undo a move or restart."
        }
        UIAccessibility.post(notification: .announcement, argument: notice)
    }

    func undo() {
        guard controlsEnabled, run.count > 0 else { return }
        clearNotice()
        duration = reduced ? 0 : 0.14
        run.undo()
        progress.save(run)
        feedback.play(.undo, options: progress.options)
    }

    func restart() {
        guard controlsEnabled, run.count > 0 else { return }
        clearNotice()
        duration = 0
        run.restart()
        notice = "Back at the start. Replay for a clean star."
        progress.save(run)
        feedback.play(.undo, options: progress.options)
    }

    func move(_ direction: Direction) {
        guard controlsEnabled else { return }
        clearNotice()
        let origin = run.position
        guard run.move(direction) else {
            blocked = direction
            notice = "Blocked \(direction.rawValue). Try another direction."
            feedback.play(.blocked, options: progress.options)
            return
        }
        gliding = true
        let length = origin.distance(to: run.position)
        duration = reduced ? 0 : 0.105 + 0.049 * Double(length)
        progress.save(run)
        feedback.play(.glide, options: progress.options)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(duration))
            if run.won {
                feedback.play(.win, options: progress.options)
                if !reduced { try? await Task.sleep(for: .milliseconds(180)) }
                resultVisible = true
            }
            gliding = false
        }
    }
}

@MainActor
private final class Feedback {
    enum Cue: CaseIterable { case glide, undo, blocked, win }
    private var sounds: [Cue: AVAudioPlayer] = [:]

    func play(_ cue: Cue, options: Options) {
        if options.haptics {
            switch cue {
            case .win: UINotificationFeedbackGenerator().notificationOccurred(.success)
            case .blocked: UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            default: UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        }
        guard options.sound else { return }
        if sounds.isEmpty {
            try? AVAudioSession.sharedInstance().setCategory(.ambient)
            for c in Cue.allCases {
                if let player = try? AVAudioPlayer(data: Self.effect(c)) {
                    player.prepareToPlay()
                    sounds[c] = player
                }
            }
        }
        sounds[cue]?.currentTime = 0
        sounds[cue]?.play()
    }

    // Single short frequency sweeps follow the original game's feedback cues.
    private static func effect(_ cue: Cue) -> Data {
        let parameters: (Double, Double, Double) = switch cue {
        case .glide: (360, 550, 0.085)
        case .blocked: (155, 105, 0.105)
        case .undo: (390, 265, 0.09)
        case .win: (560, 980, 0.28)
        }
        let (start, end, seconds) = parameters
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
        for i in 0..<frames {
            let fraction = Double(i) / Double(frames)
            phase += 2 * Double.pi * (start + (end - start) * fraction) / Double(rate)
            write(Int16(4000 * sin(phase) * sin(.pi * fraction)))
        }
        return data
    }
}
