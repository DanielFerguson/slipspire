import Foundation

@MainActor
enum PlaytestChecks {
    static func run(_ courses: [Course]) async throws {
        let suite = "Slipspire.PlaytestChecks." + UUID().uuidString
        guard let defaults = UserDefaults(suiteName: suite) else { preconditionFailure("No test defaults") }
        defer { defaults.removePersistentDomain(forName: suite) }
        let normal = Session(courses: courses, store: ProgressStore(defaults: defaults))
        normal.progress.options.sound = false
        normal.progress.options.haptics = false
        normal.progress.options.reducedMotion = true
        normal.progress.options.showArrows = true
        normal.progress.options.sensitivity = .high

        // Keep one completed course, a replay in progress and a different
        // active attempt whose undo and move reveal must survive a relaunch.
        normal.play(0)
        normal.move(.right)
        try await Review.settled(normal)
        normal.play(0, resume: false)
        normal.move(.down)
        try await Review.settled(normal)
        normal.play(1)
        normal.move(.up)
        try await Review.settled(normal)
        normal.undo()
        try await Review.settled(normal)
        normal.move(.up)
        try await Review.settled(normal)
        normal.hint()
        normal.hint()
        let progress = normal.progress
        let saved = normal.run.bookmark
        let state = normal.run.state
        let attempt = normal.attemptID
        precondition(normal.stars == 3 && progress.records.count == 1 && progress.bookmarks.count == 2)
        precondition(progress.activeID == courses[1].id && progress.bookmark == saved)
        precondition(saved.assisted && !saved.clean && saved.moves == [.up])
        let primaryKey = ProgressStore.key
        let backupKey = primaryKey + ".backup"
        guard let primary = defaults.data(forKey: primaryKey), let backup = defaults.data(forKey: backupKey),
              primary != backup else { preconditionFailure("Expected two distinct save generations") }
        let previous = try JSONDecoder().decode(Progress.self, from: backup)
        precondition(previous.activeID == progress.activeID && previous.bookmark?.assisted == false)

        func unchanged(_ step: String) {
            precondition(!normal.isPlaytesting && normal.practiceScene == nil && normal.cleared == 1, step)
            precondition(normal.page == .game && normal.index == 1 && normal.attemptID == attempt, step)
            precondition(normal.run.bookmark == saved && normal.run.state == state, step)
            precondition(normal.help == .move && normal.suggestion == .left && normal.controlsEnabled, step)
            precondition(normal.progress == progress, step)
            precondition(defaults.data(forKey: primaryKey) == primary, "Primary changed during \(step)")
            precondition(defaults.data(forKey: backupKey) == backup, "Backup changed during \(step)")
        }

        for i in courses.indices.dropFirst(2) { normal.play(i, resume: false, whiteout: true) }
        normal.stage(.summit)
        normal.performScene()
        unchanged("normal session lock")

        let practice = normal.makePlaytest()
        var fresh = Progress()
        fresh.options = progress.options
        precondition(practice.isPlaytesting && practice.progress == fresh)
        practice.progress.options.sensitivity = .low
        practice.progress.options.showArrows = false
        practice.progress.options.whiteout = true
        for cue in Feedback.Cue.allCases { practice.previewFeedback(cue) }
        unchanged("feedback and practice options")

        // Test both ways into locked content from empty practice score tables.
        // Reverse order prevents normal campaign unlocks masking a regression.
        for i in courses.indices.reversed() {
            let course = courses[i]
            practice.play(i, resume: false, whiteout: true)
            precondition(practice.index == i && practice.controlsEnabled && practice.run.state == course.initial, course.id)
            precondition(practice.whiteoutActive == course.whiteout, course.id)
            guard let route = course.solution(from: course.initial) else { preconditionFailure(course.id) }
            for direction in route {
                practice.move(direction)
                try await Review.settled(practice)
            }
            precondition(practice.run.won && practice.resultVisible && practice.run.count == course.par, course.id)
            unchanged(course.id)
        }
        let scenes = normal.makePlaytest()
        precondition(scenes.progress == fresh, "A new practice inherited previous practice data")
        for scene in PracticeScene.allCases.reversed() {
            try await check(scene, in: scenes)
            unchanged(scene.rawValue)
        }
        scenes.play(0, resume: false)
        precondition(scenes.practiceScene == nil && scenes.run.count == 0)

        // Check a new Session and its reconstructed history before Play writes
        // another bookmark and legitimately rotates the backup.
        guard let reopened = UserDefaults(suiteName: suite) else { preconditionFailure("Cannot reopen test defaults") }
        let loaded = Session(courses: courses, store: ProgressStore(defaults: reopened))
        loaded.play(courses.count - 1)
        precondition(!loaded.isPlaytesting && loaded.page == .home && loaded.resumeIndex == 1)
        precondition(loaded.progress == progress && loaded.stars == 3 && loaded.cleared == 1)
        guard var restored = loaded.progress.resume(in: courses)?.1 else { preconditionFailure("Lost active run") }
        precondition(restored.bookmark == saved && restored.state == state)
        restored.undo()
        precondition(restored.count == 0 && restored.state == courses[1].initial && restored.assisted && !restored.clean)
        unchanged("relaunch")
        print("PASS isolated practice, \(courses.count) courses, \(PracticeScene.allCases.count) scenes twice, unchanged primary and backup")
    }

    private static func check(_ scene: PracticeScene, in practice: Session) async throws {
        practice.stage(scene)
        precondition(practice.practiceScene == scene && practice.course.id == scene.courseID, scene.rawValue)
        let start = scene.setup(in: practice.course)
        precondition(practice.controlsEnabled && practice.run.bookmark == start.bookmark && practice.run.state == start.state,
                     scene.rawValue)
        var expected = start
        if let d = scene.direction { expected.move(d) } else { expected.undo() }
        for pass in 1...2 {
            let label = "\(scene.rawValue) pass \(pass)"
            let bumps = practice.bumpID
            practice.performScene()
            if scene == .wall {
                precondition(practice.bumpID == bumps + 1 && practice.blocked == scene.direction, label)
            } else {
                precondition(practice.gliding && practice.flight?.isUndo == (scene == .undo), label)
            }
            try await Review.settled(practice)
            precondition(practice.practiceScene == scene && practice.run.bookmark == expected.bookmark, label)
            precondition(practice.run.state == expected.state && practice.resultVisible == expected.won, label)
        }
    }
}
