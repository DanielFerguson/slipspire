import Foundation

@MainActor
enum SwipeChecks {
    static func run(_ courses: [Course]) async throws {
        let campaign = Session(courses: courses, store: nil)
        let lab = campaign.makePlaytest()
        lab.progress.options.sound = false
        lab.progress.options.haptics = false
        lab.progress.options.reducedMotion = false
        guard let goal = courses.firstIndex(where: { $0.id == "goal_glide" }),
              let wind = courses.firstIndex(where: { $0.id == "current_white_wind" }) else {
            preconditionFailure("Missing quick swipe fixtures")
        }

        // All three inputs arrive on the main actor without yielding. The
        // first flight and its save must stay intact until the landing.
        lab.play(goal)
        lab.swipe(.up)
        guard let first = lab.flight else { preconditionFailure("Idle swipe did not launch") }
        lab.swipe(.left)
        lab.swipe(.down)
        precondition(lab.gliding && lab.flight?.start == first.start && lab.run.state == first.slide.state)
        precondition(lab.run.bookmark.moves == [.up] && lab.progress.bookmark == lab.run.bookmark)
        precondition(!lab.resultVisible && lab.progress.records[lab.course.id] == nil)
        try await Review.settled(lab)
        precondition(lab.run.bookmark.moves == [.up, .left], "First queued swipe must win")
        precondition(lab.run.won && lab.resultVisible && lab.run.count == 2 && lab.flight == nil)
        precondition(lab.progress.records[lab.course.id]?.best == 2 && lab.progress.bookmark == nil)

        // Reject attempts to queue both during a winning flight and on its
        // result screen. Down would be legal after Up on the next attempt.
        lab.stage(.perfect)
        lab.swipe(.left)
        precondition(lab.gliding && lab.run.won)
        lab.swipe(.down)
        try await Review.settled(lab)
        lab.swipe(.down)
        precondition(lab.resultVisible && lab.run.count == 2 && !lab.gliding)
        lab.play(goal)
        lab.swipe(.up)
        lab.move(.left)
        try await Review.settled(lab)
        precondition(lab.run.bookmark.moves == [.up], "Winning input leaked or a button queued a move")

        lab.undo()
        precondition(lab.flight?.isUndo == true)
        lab.swipe(.down)
        try await Review.settled(lab)
        precondition(lab.run.state == lab.course.initial && lab.run.count == 0 && !lab.run.clean)
        precondition(lab.progress.bookmark == lab.run.bookmark && lab.controlsEnabled)

        // An open sheet blocks both new input and a pending handoff.
        lab.sheet = .settings
        lab.swipe(.up)
        precondition(!lab.gliding && lab.run.count == 0)
        lab.sheet = nil
        lab.swipe(.up)
        lab.sheet = .settings
        lab.swipe(.left)
        try await Review.settled(lab)
        precondition(lab.run.bookmark.moves == [.up], "Swipe accepted under Settings")
        lab.sheet = nil
        lab.play(goal)
        lab.swipe(.up)
        lab.swipe(.left)
        lab.sheet = .instructions
        try await Review.settled(lab)
        precondition(lab.run.bookmark.moves == [.up], "Buffered swipe executed under a sheet")
        lab.sheet = nil
        lab.swipe(.down)
        try await Review.settled(lab)
        precondition(lab.run.bookmark.moves == [.up, .down], "Closing a sheet replayed stale input")

        // Right is legal from the respawn point. Sending it during a fall
        // must leave the replacement attempt untouched.
        lab.stage(.fall)
        let beforeBreak = lab.attemptID
        lab.swipe(.down)
        precondition(lab.flight?.slide.failure == .fragile)
        lab.swipe(.right)
        try await Review.settled(lab)
        precondition(lab.attemptID != beforeBreak && lab.run.state == lab.course.initial)
        precondition(lab.run.count == 0 && lab.run.clean && lab.progress.bookmark == lab.run.bookmark)
        lab.swipe(.right)
        try await Review.settled(lab)
        precondition(lab.run.bookmark.moves == [.right] && lab.controlsEnabled && lab.blocked == nil)

        // The second move here does not win. Down is legal after either
        // landing, so a second queue slot or last-input-wins both fail.
        lab.play(wind, whiteout: true)
        var expected = Attempt(courses[wind], whiteout: true)
        expected.move(.up)
        expected.move(.right)
        lab.swipe(.up)
        lab.swipe(.right)
        lab.swipe(.down)
        try await Review.settled(lab)
        precondition(lab.whiteoutActive && lab.controlsEnabled && lab.run.count == 2)
        precondition(lab.run.bookmark == expected.bookmark && lab.progress.bookmark == expected.bookmark)
        precondition(lab.run.state == expected.state && lab.run.visited == expected.visited)
        precondition(campaign.progress == Progress(), "Swipe checks modified campaign progress")
        print("PASS quick swipes, single buffered turn, win, Undo, sheets, ice break and Whiteout")
    }
}
