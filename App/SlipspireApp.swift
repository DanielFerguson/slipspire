import SwiftUI
import Observation

@main
struct SlipspireApp: App {
    @State private var session = Session.load()

    var body: some Scene {
        WindowGroup {
            if let session {
                RootView()
                    .environment(session)
                    .preferredColorScheme(.dark)
                    .task(id: session.progress.options.sound) { await session.prepareFeedback() }
            } else {
                ContentUnavailableView("Courses unavailable", systemImage: "snowflake",
                    description: Text("Slipspire couldn’t load the course library. Please reinstall this build."))
            }
        }
    }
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
    private var queuedSwipe: Direction?
    @ObservationIgnored private var landingPause: Task<Void, Never>?
    private(set) var resultVisible = false
    private(set) var suggestion: Direction?
    private(set) var notice: String?
    private(set) var blocked: Direction?
    private(set) var bumpID = 0
    private(set) var attemptID = UUID()
    private(set) var help = Help.hidden
    private(set) var previousBest: Int?
    #if DEBUG
    private(set) var isPlaytesting = false
    private(set) var practiceScene: PracticeScene?
    private(set) var practiceStart: Attempt?
    #endif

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
    var acceptsSwipe: Bool {
        guard page == .game, sheet == nil, !run.won, queuedSwipe == nil else { return false }
        guard let flight else { return true }
        return !flight.isUndo && !flight.slide.failed
    }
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
        guard !gliding, courses.indices.contains(i) else { return }
        #if DEBUG
        if isPlaytesting {
            let start = Attempt(courses[i], whiteout: whiteout ?? progress.options.whiteout)
            beginPlaytest(i, start: start, scene: nil)
            return
        }
        #endif
        guard i <= cleared else { return }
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

    func prepareFeedback() async {
        if progress.options.sound { await feedback.prepare() }
    }

    func rewardFeedback(_ order: Int) {
        guard page == .game, resultVisible else { return }
        feedback.play(order == 0 ? .clear : order == 1 ? .target : .clean, options: progress.options)
    }

    func undo() {
        guard controlsEnabled, let direction = run.lastDirection else { return }
        clearNotice()
        // A stranded save can contain several moves inside the same trap.
        let memory = whiteoutActive ? run.visited : nil
        let recovering = stranded
        run.undo()
        let slide = course.slide(from: run.state, toward: direction)
        var skipped = false
        while recovering && stranded && run.count > 0 { run.undo(); skipped = true }
        progress.save(run)
        notice = recovering ? "Back on a route to the beacon." : "Move undone. Restart for a fresh Clean star."
        feedback.play(.undo, options: progress.options)
        if !skipped {
            animate(Flight(course: course, origin: run.state, slide: slide, undo: true, reduced: reduced, memory: memory))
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
        #if DEBUG
        if isPlaytesting { return course.whiteout && progress.options.whiteout }
        #endif
        return course.whiteout && progress.options.whiteout && progress.records[course.id] != nil
    }

    // A second finger stroke may finish before the skater arrives. Keep only
    // one input, and let the current collision and its feedback happen first.
    func swipe(_ direction: Direction) {
        guard acceptsSwipe else { return }
        if gliding {
            queuedSwipe = direction
            landingPause?.cancel()
        } else {
            move(direction)
        }
    }

    func cancelQueuedSwipe() { queuedSwipe = nil }

    func move(_ direction: Direction) {
        guard controlsEnabled else { return }
        clearNotice()
        let origin = run.state
        let memory = whiteoutActive ? run.visited : nil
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
        feedback.play(.glide, options: progress.options)
        animate(Flight(course: course, origin: origin, slide: slide, undo: false, reduced: reduced, memory: memory))
    }

    private func animate(_ action: Flight) {
        flight = action
        gliding = true
        Task { @MainActor in
            // Use the same timestamps as the renderer. Do not replay a queue
            // of missed impacts if the app resumes after a long interruption.
            func wait(until time: TimeInterval) async {
                try? await Task.sleep(until: action.start + .seconds(time), clock: .continuous)
            }
            if !action.isUndo {
                for cue in action.cues {
                    await wait(until: cue.time)
                    guard ContinuousClock.now < action.start + .seconds(cue.time + 0.1) else { continue }
                    feedback.play(cue.effect, options: progress.options)
                }
                await wait(until: action.timing.impactTime)
                if ContinuousClock.now < action.start + .seconds(action.timing.impactTime + 0.2) {
                    feedback.play(impact(for: action), options: progress.options)
                }
            }
            // Only the resting tail can be interrupted. A swipe arriving
            // during that tail wakes it immediately without cancelling travel.
            if queuedSwipe == nil {
                let deadline = action.start + .seconds(action.timing.duration)
                if deadline > .now {
                    let pause = Task<Void, Never> { try? await Task.sleep(until: deadline, clock: .continuous) }
                    landingPause = pause
                    await pause.value
                    landingPause = nil
                }
            }
            let next = queuedSwipe
            queuedSwipe = nil
            flight = nil
            if run.won {
                resultVisible = true
            } else if action.slide.failed {
                attemptID = UUID()
                notice = action.slide.failure == .fragile
                    ? "The ice broke. Fresh start, with every crack healed."
                    : "That wind loops back on itself. Try a new route."
            } else if !action.isUndo {
                let old = action.origin
                let opened = course.gates.values.contains { !old.gateOpen($0) && run.state.gateOpen($0) }
                let collected = old.collected != run.state.collected
                if collected {
                    notice = course.goalActive(run.state) ? "Seal lifted. Reach the beacon." : "One rune left to find."
                } else if opened { notice = "Gate open." }
                else if old.cracked != run.state.cracked { notice = "Cracked ice breaks on the next crossing." }
                else if action.slide.blockOrigin != nil { notice = "The block moved. Look for a new stopping point." }
                checkRoute()
            }
            gliding = false
            if let next, controlsEnabled {
                move(next)
                return
            }
            if !run.won {
                announce(notice ?? "Column \(run.position.x), row \(run.position.y). \(run.count) moves.")
            }
        }
    }

    private func impact(for flight: Flight) -> Feedback.Cue {
        if run.won { return chapterEnd ? .summit : .win }
        if flight.slide.failed { return .fall }
        if flight.slide.blockOrigin != nil { return .block }
        let old = flight.origin
        let opened = course.gates.values.contains { !old.gateOpen($0) && run.state.gateOpen($0) }
        if (old.collected != run.state.collected || opened) && !flight.cues.contains(where: { $0.effect == .unlock }) {
            return .unlock
        }
        if old.cracked != run.state.cracked && !flight.cues.contains(where: { $0.effect == .crack }) { return .crack }
        if course.powder.contains(run.position) { return .powder }
        if let contact = flight.contact, course.crystals.contains(contact) { return .crystal }
        return .landing
    }
}

#if DEBUG
extension Session {
    // The playtest session has its own attempts, feedback, options and score
    // table. It never receives the campaign store or a live campaign binding.
    func makePlaytest() -> Session {
        let lab = Session(courses: courses, store: nil)
        lab.isPlaytesting = true
        lab.progress.options = progress.options
        return lab
    }

    private func beginPlaytest(_ i: Int, start: Attempt, scene: PracticeScene?) {
        practiceScene = scene
        practiceStart = scene == nil ? nil : start
        index = i
        previousBest = progress.records[start.course.id]?.best
        clearNotice()
        run = start
        notice = scene?.instruction
        attemptID = UUID()
        progress.save(run)
        resultVisible = false
        page = .game
    }

    func stage(_ scene: PracticeScene) {
        guard isPlaytesting, !gliding, let i = courses.firstIndex(where: { $0.id == scene.courseID }) else { return }
        beginPlaytest(i, start: scene.setup(in: courses[i]), scene: scene)
    }

    func performScene() {
        guard isPlaytesting, !gliding, page == .game, sheet == nil,
              let scene = practiceScene, let start = practiceStart else { return }
        // Restore the staged attempt after a failure, win or manual input.
        // A normal move still drives the real renderer, haptics and scoring.
        if run.bookmark != start.bookmark { beginPlaytest(index, start: start, scene: scene) }
        if let direction = scene.direction { move(direction) } else { undo() }
    }

    var previewSoundsReady: Bool { feedback.previewSoundsReady }

    func previewFeedback(_ cue: Feedback.Cue) {
        guard isPlaytesting, !gliding else { return }
        feedback.play(cue, options: progress.options)
    }
}
#endif
