import Foundation
import Testing
@testable import Ice

private func board(_ id: String, whiteout: Bool = false,
                   fragile: Set<Square> = [], currents: [Square: Direction] = [:]) -> Course {
    Course(id: id, name: id, hint: "Glide", par: 2, width: 4, height: 3,
           start: Square(x: 0, y: 0), goal: Square(x: 3, y: 2), walls: [], crystals: [],
           whiteout: whiteout, fragile: fragile, currents: currents)
}

private func withStore(_ body: (ProgressStore) throws -> Void) throws {
    let suite = "SlipspireProgressTests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    try body(ProgressStore(defaults: defaults))
}

@Test func undoAfterRelaunchRestoresEveryMechanic() throws {
    let trigger = Square(x: 1, y: 1), landing = Square(x: 2, y: 0)
    let course = Course(id: "mechanics", name: "Mechanics", hint: "Push", par: 2,
                        width: 5, height: 3, start: Square(x: 0, y: 1), goal: Square(x: 4, y: 2),
                        walls: [], crystals: [], fragile: [trigger], blocks: [Square(x: 2, y: 1)],
                        pressureSwitches: [landing: "a"], toggleSwitches: [trigger: "b"],
                        runes: [landing: "r"])
    var run = Attempt(course)
    run.move(.right)
    let afterPush = run.state
    #expect(afterPush.blocks == [Square(x: 4, y: 1)])
    #expect(afterPush.cracked == [trigger])
    #expect(afterPush.gateOpen("b"))
    run.move(.up)
    #expect(run.state.gateOpen("a"))
    #expect(run.state.collected == ["r"])
    run.reveal()
    var old = try #require(Attempt(restoring: run.bookmark, on: course))
    #expect(old.state == run.state)
    #expect(old.lastDirection == .up)
    old.undo()
    #expect(old.state == afterPush)
    #expect(old.lastDirection == .right)
    old.undo()
    #expect(old.state == course.initial)
    #expect(old.lastDirection == nil)
    #expect(!old.clean && old.assisted)
    old.restart()
    #expect(old.clean && !old.assisted)
}

@Test func failedSlidesResetAndCannotBeReplayedAsBookmarks() {
    let ice = board("ice", whiteout: true, fragile: [Square(x: 1, y: 0)])
    var run = Attempt(ice, whiteout: true)
    run.move(.right)
    run.reveal()
    #expect(ice.slide(from: run.state, toward: .left).failure == .fragile)
    let moved = run.move(.left)
    #expect(moved)
    #expect(run.count == 0 && run.state == ice.initial)
    #expect(run.clean && run.whiteout && !run.assisted)
    let failed = Attempt.Bookmark(id: ice.id, moves: [.right, .left], clean: true)
    #expect(Attempt(restoring: failed, on: ice) == nil)

    let loop = board("loop", currents: [Square(x: 0, y: 0): .right, Square(x: 1, y: 0): .left])
    var looping = Attempt(loop)
    looping.reveal()
    #expect(loop.slide(from: loop.initial, toward: .right).failure == .loop)
    looping.move(.right)
    #expect(looping.state == loop.initial && looping.count == 0 && !looping.assisted)
}

@Test func resumingOneCoursePreservesOtherBookmarks() throws {
    try withStore { store in
        let one = board("one"), two = board("two"), third = board("third")
        let courses = [one, two, third]
        var progress = Progress()
        var first = Attempt(one)
        first.move(.right)
        first.move(.down)
        progress.save(first)
        var next = Attempt(two)
        next.move(.down)
        next.reveal()
        progress.save(next)
        var replay = Attempt(one)
        replay.move(.right)
        progress.save(replay)
        store.write(progress)
        var restored = store.load(courses: courses)
        #expect(restored.resume(in: courses)?.1.bookmark == replay.bookmark)
        #expect(restored.attempt(for: two)?.bookmark == next.bookmark)
        replay.move(.down)
        restored.save(replay)
        store.write(restored)
        let afterReplay = store.load(courses: courses)
        #expect(afterReplay.attempt(for: one) == nil)
        #expect(afterReplay.resume(in: courses)?.1.bookmark == next.bookmark)
        #expect(afterReplay.firstUncleared(in: courses) == 1)
    }
}

@Test func whiteoutAndIndependentRecords() throws {
    let course = board("exam", whiteout: true)
    var progress = Progress()
    var first = Attempt(course)
    first.reveal()
    first.move(.right)
    first.move(.down)
    progress.save(first)
    #expect(progress.records[course.id] == Record(best: 2, clean: true, unassisted: false))

    var replay = Attempt(course)
    replay.setWhiteout(true)
    replay.move(.down)
    replay.setWhiteout(false)
    #expect(replay.whiteout)
    replay.reveal()
    replay.undo()
    replay.setWhiteout(false)
    #expect(replay.whiteout && replay.assisted && !replay.clean)
    replay.move(.right)
    progress.save(replay)
    var resumed = try #require(progress.attempt(for: course))
    #expect(resumed.bookmark == replay.bookmark)
    #expect(resumed.visited == Set((0...3).map { Square(x: $0, y: 0) }))
    resumed.move(.down)
    progress.save(resumed)
    #expect(progress.records[course.id]?.whiteout == false)
    #expect(progress.records[course.id]?.unassisted == false)

    replay.restart()
    #expect(replay.whiteout && replay.clean && !replay.assisted)
    #expect(replay.visited == [course.start])
    replay.move(.down)
    replay.move(.right)
    progress.save(replay)
    progress.save(first)
    #expect(progress.records[course.id] == Record(best: 2, clean: true, unassisted: true, whiteout: true))
    #expect(progress.records[course.id]?.medals(course) == 3)
    #expect(!Attempt(board("plain"), whiteout: true).whiteout)
}

@Test func preservesV1ScoresAndToleratesMalformedSettings() throws {
    try withStore { store in
        let courses = [board("one"), board("two")]
        let v1 = Data(#"""
        {
          "records":{"one":{"best":2,"clean":true}},
          "bookmark":{"id":"two","moves":["right"],"clean":false},
          "options":{"sound":false,"sensitivity":"unsupported","showArrows":true,"haptics":"bad"}
        }
        """#.utf8)
        store.defaults.set(v1, forKey: ProgressStore.legacyKey)
        let loaded = store.load(courses: courses)
        #expect(loaded.records["one"] == Record(best: 2, clean: true, unassisted: false))
        #expect(loaded.resume(in: courses)?.1.lastDirection == .right)
        #expect(loaded.resume(in: courses)?.1.clean == false)
        #expect(loaded.resume(in: courses)?.1.assisted == true)
        #expect(!loaded.options.sound && loaded.options.showArrows)
        #expect(loaded.options.haptics && !loaded.options.whiteout)
        #expect(loaded.options.sensitivity == .standard)
        #expect(store.defaults.data(forKey: ProgressStore.legacyKey) == v1)
        #expect(store.defaults.data(forKey: ProgressStore.key) != nil)
        #expect(store.load(courses: courses) == loaded)
    }
}

@Test func switchbackMigrationKeepsOnlyThePlayablePrefix() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    let courses = try Campaign.read(root.appendingPathComponent("App/Courses"))
    let course = try #require(courses.first { $0.id == "switchback" })
    let scores = Dictionary(uniqueKeysWithValues: courses.prefix { $0.id != course.id }.map {
        ($0.id, ["best": $0.par, "clean": true] as [String: Any])
    })
    try withStore { store in
        let v1 = try JSONSerialization.data(withJSONObject: [
            "records": scores,
            "bookmark": ["id": course.id, "moves": ["up", "left", "down"], "clean": true] as [String: Any]
        ])
        store.defaults.set(v1, forKey: ProgressStore.legacyKey)
        #expect(store.load().bookmark?.moves == [.up, .left, .down])
        var migrated = store.load(courses: courses)
        var run = try #require(migrated.resume(in: courses)?.1)
        #expect(run.bookmark == Attempt.Bookmark(id: course.id, moves: [.up], clean: false, assisted: true))
        #expect(run.position == Square(x: 7, y: 1))
        #expect(store.load(courses: courses) == migrated)
        #expect(store.defaults.data(forKey: ProgressStore.legacyKey) == v1)
        let route = try #require(course.solution(from: run.state))
        for direction in route { run.move(direction) }
        migrated.save(run)
        #expect(migrated.records[course.id]?.unassisted == false)
        #expect(migrated.records[course.id]?.clean == false)
    }
    try withStore { store in
        // The identical blocked input in a current save is corruption.
        let v2 = Data(#"{"records":{},"bookmarks":{"switchback":{"id":"switchback","moves":["up","left"],"clean":true}}}"#.utf8)
        store.defaults.set(v2, forKey: ProgressStore.key)
        #expect(store.load(courses: [course]).bookmarks.isEmpty)
    }
}

@Test func validLegacyRunsKeepCleanAndRequireFreshStartForSolo() throws {
    let course = board("one")
    for moves in [[Direction.right], []] {
        try withStore { store in
            let v1 = try JSONSerialization.data(withJSONObject: [
                "records": [:],
                "bookmark": ["id": course.id, "moves": moves.map(\.rawValue), "clean": true] as [String: Any]
            ])
            store.defaults.set(v1, forKey: ProgressStore.legacyKey)
            var migrated = store.load(courses: [course])
            var run = try #require(migrated.attempt(for: course))
            #expect(run.bookmark == Attempt.Bookmark(id: course.id, moves: moves, clean: true, assisted: !moves.isEmpty))
            if moves.isEmpty { run.move(.right) }
            run.move(.down)
            migrated.save(run)
            #expect(migrated.records[course.id] == Record(best: 2, clean: true, unassisted: moves.isEmpty))
        }
    }
}

@Test func malformedLegacyRunRecoversOnlyAValidMatchingBackup() throws {
    let course = board("one")
    for (id, direction, recovered) in [("one", "down", true), ("one", "up", false), ("other", "down", false)] {
        try withStore { store in
            let broken = Data(#"{"records":{},"bookmark":{"id":"one","moves":5,"clean":true}}"#.utf8)
            let backup = Data("""
            {"records":{},"bookmark":{"id":"\(id)","moves":["\(direction)"],"clean":true}}
            """.utf8)
            store.defaults.set(broken, forKey: ProgressStore.legacyKey)
            store.defaults.set(backup, forKey: ProgressStore.legacyKey + ".backup")
            let migrated = store.load(courses: [course])
            let expected = Attempt.Bookmark(id: course.id, moves: [.down], clean: true, assisted: true)
            #expect(migrated.bookmark == (recovered ? expected : nil))
        }
    }
}

@Test func onlyExplicitlyCorruptBookmarksRecoverFromBackup() throws {
    let one = board("one"), two = board("two")
    let courses = [one, two]
    for direction in ["sideways", "up"] { // undecodable, then blocked
        try withStore { store in
            var backup = Progress()
            var first = Attempt(one)
            first.move(.right)
            first.move(.down)
            backup.save(first)
            var replay = Attempt(one)
            replay.move(.down)
            backup.save(replay)
            var next = Attempt(two)
            next.move(.right)
            next.reveal()
            backup.save(next)
            store.write(backup)
            store.write(backup)
            let damaged = Data("""
            {
              "records":{"one":{"best":2,"clean":true}},
              "bookmarks":{"two":{"id":"two","moves":["\(direction)"],"clean":true}},
              "activeID":"two","options":{"sound":false}
            }
            """.utf8)
            store.defaults.set(damaged, forKey: ProgressStore.key)
            var recovered = store.load(courses: courses)
            #expect(recovered.attempt(for: one) == nil)
            #expect(recovered.resume(in: courses)?.1.bookmark == next.bookmark)
            #expect(!recovered.options.sound)
            #expect(store.load(courses: courses) == recovered)

            next.move(.down)
            recovered.save(next)
            store.write(recovered)
            let finished = store.load(courses: courses)
            #expect(finished.records.count == 2)
            #expect(finished.bookmarks.isEmpty && finished.activeID == nil)
        }
    }
}

@Test func rejectsBrokenScoresLockedCoursesAndBadBookmarks() throws {
    try withStore { store in
        let courses = [board("one"), board("two"), board("third")]
        let partial = Data(#"""
        {
          "records":{
            "one":{"best":2,"clean":true,"whiteout":true},
            "two":{"best":1,"clean":true},
            "third":{"best":2,"clean":true},
            "unknown":"bad"
          },
          "bookmarks":{
            "one":{"id":"one","moves":["right","down"],"clean":true},
            "two":{"id":"two","moves":["up"],"clean":true},
            "third":{"id":"third","moves":["right"],"clean":true},
            "typo":{"id":"one","moves":["sideways"],"clean":true}
          },
          "activeID":"third",
          "options":"malformed"
        }
        """#.utf8)
        store.defaults.set(partial, forKey: ProgressStore.key)
        let loaded = store.load(courses: courses)
        #expect(loaded.records == ["one": Record(best: 2, clean: true, unassisted: false)])
        #expect(loaded.bookmarks.isEmpty && loaded.activeID == nil)
        #expect(loaded.resume(in: courses) == nil)
        #expect(loaded.options == Options())
    }
}

@Test func recoversPreviousSaveWithoutOverwritingTheBackup() throws {
    try withStore { store in
        let courses = [board("one"), board("two")]
        var saved = Progress()
        var run = Attempt(courses[0])
        run.move(.right)
        run.move(.down)
        saved.save(run)
        store.write(saved)
        var newer = saved
        newer.options.whiteout = true
        store.write(newer)
        let backupKey = ProgressStore.key + ".backup"
        let previous = try #require(store.defaults.data(forKey: backupKey))
        store.defaults.set(Data("broken".utf8), forKey: ProgressStore.key)
        #expect(store.load(courses: courses) == saved)
        #expect(store.defaults.data(forKey: backupKey) == previous)
        let badScore = Data(#"{"records":{"one":{"best":-1,"clean":false}},"options":{"sound":false}}"#.utf8)
        store.defaults.set(badScore, forKey: ProgressStore.key)
        let repaired = store.load(courses: courses)
        #expect(repaired.records == saved.records)
        #expect(!repaired.options.sound)
    }
}

@Test func campaignRetainsEarlierCoursesAsNewChaptersUnlock() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    let courses = try Campaign.read(root.appendingPathComponent("App/Courses"))
    try withStore { store in
        // The original iPhone build had only the twelve Foundation courses.
        let previous = Dictionary(uniqueKeysWithValues: courses.prefix(12).map {
            ($0.id, ["best": $0.par, "clean": true] as [String: Any])
        })
        let v1 = try JSONSerialization.data(withJSONObject: ["records": previous])
        store.defaults.set(v1, forKey: ProgressStore.legacyKey)
        var progress = store.load(courses: courses)
        #expect(progress.firstUncleared(in: courses) == 12)
        #expect(progress.records.values.allSatisfy { !$0.unassisted })
        for (index, course) in courses.enumerated().dropFirst(12) {
            let route = try #require(course.solution(from: course.initial))
            var attempt = Attempt(course)
            for move in route.dropLast() { attempt.move(move) }
            progress.save(attempt)
            store.write(progress)
            progress = store.load(courses: courses)
            let resumed = try #require(progress.resume(in: courses))
            #expect(resumed.0 == index)
            #expect(resumed.1.state == attempt.state)
            attempt = resumed.1
            let final = try #require(route.last)
            attempt.move(final)
            #expect(attempt.won && attempt.count == course.par)
            progress.save(attempt)
            #expect(progress.firstUncleared(in: courses) == index + 1)
        }
        store.write(progress)
        let complete = store.load(courses: courses)
        #expect(complete.records.count == courses.count)
        #expect(complete.bookmarks.isEmpty)
        #expect(complete.resume(in: courses) == nil)
    }
}
