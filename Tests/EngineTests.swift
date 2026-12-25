import Foundation
import Testing
@testable import Ice

private func foundation() throws -> [Course] {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    return try Campaign.read(root.appendingPathComponent("App/Courses")).filter { $0.chapterID == "foundation" }
}

// Independent routes from the original Godot authoring report at add35f6.
private let routes = ["R", "UL", "RDL", "URDR", "DRURD", "LURDL", "RURULD", "DRDRDLUR",
                      "LDLDRDLU", "URDLDLDLUR", "URULDLURDLDL", "LULDRDRDLDLDRUR"]

@Test(arguments: routes.indices)
func originalSolution(_ index: Int) throws {
    let course = try foundation()[index]
    let route = routes[index]
    var run = Attempt(course)
    #expect(course.par == route.count)
    #expect(course.solution(from: course.start)?.count == route.count)
    for symbol in route {
        let direction = try #require(Direction.allCases.first { $0.rawValue.uppercased().first == symbol })
        let preview = run.destination(direction)
        let moved = run.move(direction)
        #expect(moved)
        #expect(run.position == preview)
        if !run.won {
            let rebuilt = try #require(Attempt(restoring: run.bookmark, on: course))
            #expect(rebuilt.position == run.position)
            #expect(rebuilt.bookmark == run.bookmark)
        }
    }
    #expect(run.won)
    #expect(run.count == course.par)
    #expect(run.clean)
    var progress = Progress()
    progress.save(run)
    #expect(progress.records[course.id]?.medals(course) == 3)
    #expect(progress.bookmark == nil)
    for d in Direction.allCases { let moved = run.move(d); #expect(!moved) }
}

@Test func reachabilityAndHints() throws {
    for course in try foundation() {
        var queue = [course.start]
        var seen: Set = [course.start]
        var trapped = 0
        while let p = queue.popLast() {
            for d in Direction.allCases {
                let next = course.glide(from: p, toward: d)
                if seen.insert(next).inserted { queue.append(next) }
            }
            guard let moves = course.solution(from: p) else { trapped += 1; continue }
            let end = moves.reduce(p) { course.glide(from: $0, toward: $1) }
            #expect(end == course.goal)
        }
        #expect(trapped == 0)
    }
}

@Test func movementContract() throws {
    let first = try foundation()[0]
    var run = Attempt(first)
    run.undo()
    run.move(.left)
    run.move(.up)
    #expect(run.count == 0)
    #expect(run.clean)
    run.move(.down)
    #expect(run.position == Square(x: 1, y: 2))
    run.undo()
    #expect(!run.clean && run.position == first.start && run.count == 0)
    run.move(.down)
    run.restart()
    #expect(run.clean && run.count == 0)
    let second = try foundation()[1]
    run = Attempt(second)
    run.move(.up)
    run.move(.left)
    #expect(run.won && run.position == Square(x: 2, y: 1))
}

@Test func cleanAndTargetAccumulate() throws {
    let courses = try foundation()
    var progress = Progress()
    let first = courses[0]
    var run = Attempt(first)
    run.move(.down)
    run.move(.up)
    run.move(.right)
    progress.save(run)
    #expect(progress.records[first.id] == Record(best: 3, clean: true))
    #expect(progress.firstUncleared(in: courses) == 1)
    run = Attempt(first)
    run.restart()
    run.move(.right)
    progress.save(run)
    #expect(progress.records[first.id] == Record(best: 1, clean: true))
    for course in courses.dropFirst() {
        run = Attempt(course)
        for step in try #require(course.solution(from: course.start)) { run.move(step) }
        progress.save(run)
    }
    #expect(progress.firstUncleared(in: courses) == 12)
}

@Test func swipeConfidence() {
    #expect(Direction.swipe(dx: 15, dy: 0, threshold: 24) == nil)
    #expect(Direction.swipe(dx: 15, dy: 0, threshold: 14) == .right)
    #expect(Direction.swipe(dx: -48, dy: 44, threshold: 24) == nil)
    #expect(Direction.swipe(dx: -60, dy: 48, threshold: 24) == .left)
    #expect(Direction.swipe(dx: 4, dy: -30, threshold: 24) == .up)
    #expect(Direction.swipe(dx: 3, dy: 42, threshold: 38) == .down)
}

@Test func bookmarksAndRecovery() throws {
    let courses = try foundation()
    let suite = "SlipspireTests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = ProgressStore(defaults: defaults)
    var progress = store.load()
    progress.save(Attempt(courses[3]))
    #expect(progress.resume(in: courses) == nil)
    var first = Attempt(courses[0])
    first.move(.down)
    first.undo()
    first.move(.down)
    progress.save(first)
    progress.options.sensitivity = .high
    store.write(progress)
    #expect(store.load() == progress)
    #expect(store.load().resume(in: courses)?.1.bookmark == first.bookmark)
    store.write(progress)
    defaults.set(Data("bad".utf8), forKey: ProgressStore.key)
    #expect(store.load() == progress)
    let bogus = Attempt.Bookmark(id: courses[0].id, moves: [.left], clean: true)
    #expect(Attempt(restoring: bogus, on: courses[0]) == nil)
}

@Test func rejectsInvalidBoards() {
    let source = "schema: ice-level/1\nid: demo\nname: Demo\nhint: Go\nexpect_moves: 1\nstatus: published\n---\n#####\n#S.G#\n#####"
    #expect(throws: Never.self) { try Campaign.parse(source, id: "demo") }
    for bad in ["open border", "preview", "duplicate", "wrong par", "ragged", "unreachable"] {
        let change = ["open border": ("#####", "####."), "preview": ("published","preview"), "duplicate": ("S.G","SSG"),
                      "wrong par": (": 1",": 2"), "ragged": ("S.G","SG"), "unreachable": ("S.G","S#G")][bad]!
        let board = source.replacingOccurrences(of: change.0, with: change.1)
        #expect(throws: Campaign.Invalid.self) { try Campaign.parse(board, id: "demo") }
    }
}

@Test func swipeReleaseCanCancelOrChangeItsMind() {
    let id = UUID()
    var swipe = Swipe(attempt: id, count: 1)
    swipe.update(dx: 55, dy: 1, sensitivity: .standard)
    #expect(swipe.selected(in: id, count: 1) == .right)
    swipe.update(dx: 42, dy: 43, sensitivity: .standard)
    #expect(swipe.selected(in: id, count: 1) == nil)
    swipe.update(dx: -72, dy: 4, sensitivity: .standard)
    #expect(swipe.selected(in: id, count: 1) == .left)
    #expect(swipe.selected(in: UUID(), count: 1) == nil)
    #expect(swipe.selected(in: id, count: 2) == nil)
    swipe.update(dx: 2, dy: 1, sensitivity: .standard)
    #expect(swipe.selected(in: id, count: 1) == nil)
}

@Test func foundationOpeningsAndConvergingPaths() throws {
    let courses = try foundation()
    for path: [Direction] in [[.right, .down, .left], [.down, .right, .down]] {
        var run = Attempt(courses[2])
        for direction in path { run.move(direction) }
        #expect(run.won && run.count == run.course.par)
    }
    for (index, options) in [(7, [Direction.right, .down]), (8, [.up, .down, .left])] {
        let course = courses[index]
        for direction in options {
            let slide = course.slide(from: course.initial, toward: direction)
            #expect(slide.moved && !slide.failed)
            #expect(course.solution(from: slide.state) != nil)
        }
    }
}

@Test func summitIsACompleteDifficultyRamp() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    let summit = try Campaign.read(root.appendingPathComponent("App/Courses")).filter { $0.chapterID == "summit" }
    #expect(summit.map(\.par) == [8, 10, 12, 14, 16, 18])
    for course in summit {
        var run = Attempt(course)
        let options = Direction.allCases.filter { course.slide(from: run.state, toward: $0).moved }
        #expect(options.count >= 2)
        var touched: Set<Square> = []
        let solution = try #require(course.solution(from: run.state))
        for step in solution {
            let slide = course.slide(from: run.state, toward: step)
            touched.formUnion(slide.path)
            run.move(step)
        }
        #expect(run.won && course.optimalRoutes == 1 && course.traps == 0)
        #expect(course.powder.isSubset(of: touched))
        #expect(Set(course.currents.keys).isSubset(of: touched))
        #expect(Set(course.gates.keys).isSubset(of: touched))
        #expect(Set(course.runes.keys).isSubset(of: touched))
    }
}
