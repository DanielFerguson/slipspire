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
                    description: Text("Slipspire couldn’t load the course library. Please reinstall this build."))
            }
        }
    }
}

struct Flight {
    let id = UUID()
    let origin: PuzzleState
    let slide: Slide
    let isUndo: Bool
    let start = Date()
    let duration: Double
}

struct Chapter: Identifiable {
    let id: String
    let title: String
    let range: Range<Int>
    let preview: Bool

    static func collect(_ courses: [Course]) -> [Chapter] {
        var groups: [Chapter] = []
        var i = 0
        while i < courses.count {
            let first = courses[i]
            let end = courses[i...].firstIndex { $0.chapterID != first.chapterID } ?? courses.count
            groups.append(Chapter(id: first.chapterID, title: first.chapter, range: i..<end, preview: first.isPreview))
            i = end
        }
        return groups
    }
}

@MainActor @Observable
final class Session {
    enum Page { case home, courses, game }
    enum Sheet: String, Identifiable {
        case settings, instructions, progress
        var id: String { rawValue }
    }
    enum Help { case hidden, clue, move }
    let courses: [Course]
    let chapters: [Chapter]
    private let store: ProgressStore?
    private let feedback = Feedback()
    var progress: Progress {
        didSet { store?.write(progress) }
    }
    var page = Page.home
    var sheet: Sheet?
    var browsing = 0
    private(set) var index = 0
    private(set) var run: Attempt
    private(set) var gliding = false
    private(set) var flight: Flight?
    private(set) var resultVisible = false
    private(set) var suggestion: Direction?
    private(set) var notice: String?
    private(set) var blocked: Direction?
    private(set) var bumpID = 0
    private(set) var attemptID = UUID()
    private(set) var help = Help.hidden
    private(set) var previousBest: Int?

    static func load() -> Session? {
        let url = Bundle.main.bundleURL.appendingPathComponent("Courses")
        guard let courses = try? Campaign.read(url) else { return nil }
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-freshUITest") || arguments.contains("-resumeUITest") {
            let suite = "com.danielferguson.slipspire.ui-tests"
            guard let defaults = UserDefaults(suiteName: suite) else { return nil }
            if arguments.contains("-freshUITest") { defaults.removePersistentDomain(forName: suite) }
            let game = Session(courses: courses, store: ProgressStore(defaults: defaults))
            game.progress.options.sound = false
            game.progress.options.haptics = false
            return game
        }
        #endif
        return Session(courses: courses, store: ProgressStore(defaults: .standard))
    }

    init(courses: [Course], store: ProgressStore?) {
        self.courses = courses
        chapters = Chapter.collect(courses)
        self.store = store
        progress = store?.load(courses: courses) ?? Progress()
        run = Attempt(courses[0])
    }

    var course: Course { run.course }
    var cleared: Int { progress.firstUncleared(in: courses) }
    var stars: Int { courses.reduce(0) { $0 + (progress.records[$1.id]?.medals($1) ?? 0) } }
    var resumeIndex: Int? { progress.resume(in: courses)?.0 }
    var nextIndex: Int { resumeIndex ?? min(cleared, courses.count - 1) }
    var allClear: Bool { cleared == courses.count }
    var reduced: Bool { progress.options.reducedMotion || UIAccessibility.isReduceMotionEnabled }
    var controlsEnabled: Bool { page == .game && !gliding && !run.won && sheet == nil }
    var whiteoutActive: Bool { run.whiteout }
    var canRestart: Bool { run.count > 0 || !run.clean || run.assisted }
    var stranded: Bool { !run.won && course.solution(from: run.state) == nil }
    var chapter: Chapter { chapters[chapterIndex(index)] }
    var chapterEnd: Bool { index + 1 == chapter.range.upperBound }
    var finale: Bool { index == courses.count - 1 }

    func chapterIndex(_ i: Int) -> Int { chapters.firstIndex { $0.range.contains(i) } ?? 0 }

    func showCourses(at i: Int) {
        guard !gliding else { return }
        browsing = chapterIndex(i)
        page = .courses
    }

    func play(_ i: Int, resume: Bool = true, whiteout: Bool? = nil) {
        guard !gliding, courses.indices.contains(i), i <= cleared else { return }
        clearNotice()
        index = i
        let item = courses[i]
        previousBest = progress.records[item.id]?.best
        let saved = resume ? progress.attempt(for: item) : nil
        run = saved ?? Attempt(item, whiteout: (whiteout ?? progress.options.whiteout) && previousBest != nil)
        attemptID = UUID()
        progress.save(run)
        resultVisible = false
        page = .game
        checkRoute()
    }

    private func clearNotice() {
        suggestion = nil
        blocked = nil
        notice = nil
        help = .hidden
    }

    private func checkRoute() {
        if stranded { notice = "There’s no path from here. Undo to get back on track." }
    }

    private func announce(_ message: String?) {
        if let message { UIAccessibility.post(notification: .announcement, argument: message) }
    }

    func hint() {
        guard controlsEnabled else { return }
        guard let route = course.solution(from: run.state), let first = route.first else {
            checkRoute()
            announce(notice)
            return
        }
        blocked = nil
        switch help {
        case .hidden:
            help = .clue
            notice = run.clue(route)
        case .clue:
            help = .move
            suggestion = first
            run.reveal()
            progress.save(run)
            notice = "Glide \(first.rawValue). \(route.count) \(route.count == 1 ? "move" : "moves") to the beacon."
        case .move:
            clearNotice()
        }
        announce(notice)
    }

    func undo() {
        guard controlsEnabled, let direction = run.lastDirection else { return }
        clearNotice()
        // A stranded save can contain several moves inside the same trap.
        let recovering = stranded
        run.undo()
        let slide = course.slide(from: run.state, toward: direction)
        var skipped = false
        while recovering && stranded && run.count > 0 { run.undo(); skipped = true }
        progress.save(run)
        notice = recovering ? "Back on a route to the beacon." : "Move undone. Restart for a fresh Clean star."
        feedback.play(.undo, options: progress.options)
        if !skipped {
            animate(Flight(origin: run.state, slide: slide, isUndo: true, duration: reduced ? 0 : 0.17))
        } else { announce(notice) }
    }

    func restart() {
        guard controlsEnabled, canRestart || run.whiteout else { return }
        clearNotice()
        run.restart()
        attemptID = UUID()
        progress.save(run)
        feedback.play(.undo, options: progress.options)
        announce("Fresh attempt. Clean star available.")
    }

    var wantsWhiteout: Bool {
        course.whiteout && progress.options.whiteout && progress.records[course.id] != nil
    }

    func move(_ direction: Direction) {
        guard controlsEnabled else { return }
        clearNotice()
        let origin = run.state
        let slide = course.slide(from: origin, toward: direction)
        guard run.move(direction) else {
            blocked = direction
            bumpID += 1
            notice = "Blocked \(direction.rawValue). Try another direction."
            checkRoute()
            announce(notice)
            feedback.play(.blocked, options: progress.options)
            return
        }
        progress.save(run)
        let length = slide.path.count + max(0, slide.blockPath.count - 1)
        let time = max(slide.failed ? 0.40 : 0, 0.105 + 0.049 * Double(length))
        feedback.play(.glide, options: progress.options)
        animate(Flight(origin: origin, slide: slide, isUndo: false, duration: reduced ? 0 : time))
    }

    private func animate(_ action: Flight) {
        flight = action
        gliding = true
        Task { @MainActor in
            if action.duration > 0 { try? await Task.sleep(for: .seconds(action.duration)) }
            flight = nil
            if run.won {
                feedback.play(chapterEnd ? .summit : .win, options: progress.options)
                if !reduced { try? await Task.sleep(for: .milliseconds(170)) }
                resultVisible = true
            } else if action.slide.failed {
                attemptID = UUID()
                notice = action.slide.failure == .fragile
                    ? "The ice broke. Fresh start, with every crack healed."
                    : "That wind loops back on itself. Try a new route."
                feedback.play(.fall, options: progress.options)
            } else if !action.isUndo {
                let old = action.origin
                let opened = course.gates.values.contains { !old.gateOpen($0) && run.state.gateOpen($0) }
                let collected = old.collected != run.state.collected
                if collected {
                    notice = course.goalActive(run.state) ? "Seal lifted. Reach the beacon." : "One rune left to find."
                } else if opened { notice = "Gate open." }
                else if old.cracked != run.state.cracked { notice = "Cracked ice breaks on the next crossing." }
                else if action.slide.blockOrigin != nil { notice = "The block moved. Look for a new stopping point." }
                feedback.play(collected || opened ? .unlock : .landing, options: progress.options)
                checkRoute()
            }
            gliding = false
            if !run.won {
                announce(notice ?? "Column \(run.position.x), row \(run.position.y). \(run.count) moves.")
            }
        }
    }
}

@MainActor
private final class Feedback {
    enum Cue: CaseIterable { case glide, undo, blocked, win, summit, landing, unlock, fall }
    private var sounds: [Cue: AVAudioPlayer] = [:]

    func play(_ cue: Cue, options: Options) {
        if options.haptics {
            switch cue {
            case .win, .summit: UINotificationFeedbackGenerator().notificationOccurred(.success)
            case .glide: break
            case .landing: UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.65)
            case .blocked, .fall: UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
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
        case .glide: (340, 520, 0.09)
        case .landing: (260, 115, 0.05)
        case .summit: (480, 1220, 0.46)
        case .unlock: (740, 1020, 0.16)
        case .fall: (255, 62, 0.25)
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
            let gain = cue == .landing ? 1500.0 : 3500.0
            write(Int16(gain * sin(phase) * sin(.pi * fraction)))
        }
        return data
    }
}
