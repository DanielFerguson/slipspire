import Foundation
import Testing
@testable import Ice

private func catalog() throws -> [Course] {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    return try Campaign.read(root.appendingPathComponent("App/Courses"))
}

// External references: the original Godot authoring report (add35f6) for the
// six later packs, followed by the independent Python audit for Summit.
private let chapterRoutes = [
    ("powder", "DR ULL URRD DLDRR RRDDLL RDDLUULD"),
    ("ridges", "DLDR DURDL RUDLRU ULURDLU RULULDUR"),
    ("currents", "DRUUL UURL DLULU URULLL RULUURD"),
    ("shifting", "DLUUR DLULU DLDRU LDLUULU DRDRDRUL"),
    ("fracture", "URD RDLU RULDR DLDRUL RULULUR"),
    ("mechanisms", "RDLU LDLUR LURUL LURDRUL DRULR RDULDLDUR LURLDURDLUL"),
    ("summit", "ULULDRDL DLLURDRDUL DLDLRULDRDRD RULUDRDLDRDURU RRULURDULDLURDRL RDLRULULDRURULDLDR")
]

@Test func chapterRoutesStillPlayAtPar() throws {
    let courses = try catalog()
    try #require(courses.count == 51)
    #expect(courses.prefix(12).allSatisfy { $0.chapterID == "foundation" })
    var index = 12
    for (chapter, paths) in chapterRoutes {
        let routes = paths.split(separator: " ")
        for (offset, path) in routes.enumerated() {
            let course = courses[index]
            index += 1
            #expect(course.chapterID == chapter)
            #expect(course.whiteout == (offset == routes.count - 1))
            #expect(course.par == path.count)
            var state = course.initial
            for letter in path {
                let direction = try #require(Direction.allCases.first { $0.rawValue.uppercased().first == letter })
                let slide = course.slide(from: state, toward: direction)
                try #require(slide.moved && !slide.failed, "\(course.id) \(path)")
                state = slide.state
            }
            #expect(state.won && state.position == course.goal, "\(course.id) \(path)")
        }
    }
    #expect(index == courses.count)
}

@Test func shortestHintFromEveryReachableState() throws {
    for course in try catalog() {
        var pending = [course.initial]
        var seen: Set = [course.initial]
        while let state = pending.popLast() {
            let route = try #require(course.solution(from: state), "\(course.id) \(state)")
            #expect(route.isEmpty == state.won)
            for direction in Direction.allCases {
                let slide = course.slide(from: state, toward: direction)
                if route.first == direction {
                    #expect(slide.moved && !slide.failed)
                    #expect(course.solution(from: slide.state) == Array(route.dropFirst()))
                }
                if !slide.moved {
                    #expect(slide.state == state && !slide.failed)
                    continue
                }
                #expect(!state.won)
                var point = state.position
                for step in slide.path {
                    #expect(point.distance(to: step) == 1)
                    point = step
                }
                #expect(point == slide.state.position)
                if slide.failed {
                    #expect(slide.failure == .fragile && state.cracked.contains(point))
                    continue
                }
                // No alternative first move can lead to a shorter route.
                let remaining = try #require(course.solution(from: slide.state), "\(course.id)")
                #expect(route.count <= remaining.count + 1)
                if seen.insert(slide.state).inserted { pending.append(slide.state) }
            }
        }
        #expect(course.reachableStates == seen.count)
        #expect(course.traps == 0)
        #expect(course.optimalRoutes == (course.id == "first_drift" ? 2 : 1))
    }
}

private func cell(_ x: Int, _ y: Int = 0) -> Square { Square(x: x, y: y) }

@Test func powderAndDirectedRidges() {
    let course = Course(id: "ridge", name: "Ridge", hint: "", par: 2, width: 5, height: 3,
                        start: cell(0), goal: cell(4, 2), walls: [], crystals: [],
                        powder: [cell(3)], ridges: [cell(1): [.right]])
    let first = course.slide(from: course.initial, toward: .right)
    #expect(first.path == [cell(1)])
    #expect(!course.slide(from: first.state, toward: .right).moved)
    let stop = course.slide(from: PuzzleState(position: cell(4)), toward: .left)
    #expect(stop.path == [cell(3)])
    #expect(course.slide(from: stop.state, toward: .left).path == [cell(2), cell(1), cell(0)])
}

@Test func fragileCrossedTwiceInOneSlideCracksOnlyOnLanding() {
    let course = Course(id: "ice", name: "Ice", hint: "", par: 2, width: 5, height: 3,
                        start: cell(0), goal: cell(4, 2), walls: [], crystals: [],
                        fragile: [cell(1)], currents: [cell(2): .left])
    let bent = course.slide(from: course.initial, toward: .right)
    #expect(bent.moved && !bent.failed)
    #expect(bent.path == [cell(1), cell(2), cell(1), cell(0)])
    #expect(bent.state.position == course.start && bent.state.cracked == [cell(1)])
    let broken = course.slide(from: bent.state, toward: .right)
    #expect(broken.failure == .fragile)
    #expect(broken.path == [cell(1)] && broken.state.position == cell(1))
}

@Test func blockIgnoresSurfaceTriggersAndNeverCoversGoal() {
    let course = Course(id: "push", name: "Push", hint: "", par: 2, width: 5, height: 3,
                        start: cell(0), goal: cell(4), walls: [], crystals: [],
                        powder: [cell(2)], currents: [cell(3): .down], blocks: [cell(1)])
    let push = course.slide(from: course.initial, toward: .right)
    #expect(push.blockOrigin == cell(1))
    #expect(push.blockPath == [cell(2), cell(3)])
    #expect(push.path == [cell(1)] && push.state.blocks == [cell(3)])
    let stop = course.slide(from: push.state, toward: .right)
    #expect(stop.path == [cell(2)])
    #expect(!course.slide(from: stop.state, toward: .right).moved)
}

@Test func pressureRequiresLandingButToggleIsImmediate() {
    let course = Course(id: "gates", name: "Gates", hint: "", par: 2, width: 5, height: 3,
                        start: cell(0), goal: cell(4, 2), walls: [], crystals: [],
                        pressureSwitches: [cell(1): "p"], toggleSwitches: [cell(3): "t"],
                        gates: [cell(2): "p", cell(4): "t"])
    let held = course.slide(from: course.initial, toward: .right)
    #expect(held.path == [cell(1)] && held.state.gateOpen("p"))
    let crossed = course.slide(from: held.state, toward: .right)
    #expect(crossed.path == [cell(2), cell(3), cell(4)])
    #expect(crossed.state.gateOpen("t") && !crossed.state.gateOpen("p"))
    let switchedOff = course.slide(from: crossed.state, toward: .left)
    #expect(switchedOff.path == [cell(3)] && !switchedOff.state.gateOpen("t"))
}

@Test func sealedGoalIsPassableAndHintDependsOnCollectedRunes() {
    let course = Course(id: "runes", name: "Runes", hint: "", par: 2, width: 5, height: 3,
                        start: cell(0), goal: cell(2), walls: [], crystals: [],
                        runes: [cell(3): "sun", cell(4): "moon"], goalRequires: ["sun", "moon"])
    let crossed = course.slide(from: course.initial, toward: .right)
    #expect(crossed.path == [cell(1), cell(2), cell(3), cell(4)] && !crossed.state.won)
    #expect(course.goalActive(crossed.state))
    #expect(course.solution(from: crossed.state) == [.left])
    let finish = course.slide(from: crossed.state, toward: .left)
    #expect(finish.path == [cell(3), cell(2)] && finish.state.won)
    let returned = [.down, .left, .up].reduce(crossed.state) { course.slide(from: $0, toward: $1).state }
    #expect(returned.position == course.start)
    #expect(course.solution(from: returned) == [.right])
    #expect(course.solution(from: course.initial) == [.right, .left])
}

@Test func reachableTrapHasNoHint() {
    let course = Course(id: "trap", name: "Trap", hint: "", par: 1, width: 5, height: 3,
                        start: cell(0), goal: cell(4), walls: [cell(1, 1), cell(0, 2)], crystals: [],
                        ridges: [cell(0, 1): [.up]])
    let stuck = course.slide(from: course.initial, toward: .down).state
    #expect(course.traps == 1 && course.optimalRoutes == 1)
    #expect(course.solution(from: stuck) == nil)
}

@Test func rejectsBrokenChapterMetadataAndReachableCurrentLoops() throws {
    let source = """
    schema: ice-level/2
    id: demo
    name: Demo
    hint: Go
    status: published
    expect_moves: 1
    expect_optimal_routes: 1
    expect_max_traps: 0
    ---
    ######
    #S..G#
    #....#
    ######
    """
    func load(_ board: String) throws -> Course {
        try Campaign.parse(board, id: "demo", chapterID: "summit")
    }
    #expect(throws: Campaign.Invalid.self) {
        try load(source.replacingOccurrences(of: "published", with: "preview"))
    }
    #expect(throws: Campaign.Invalid.self) {
        try load(source.replacingOccurrences(of: "---", with: "tags: demo, developer_preview\n---"))
    }
    let plain = try load(source)
    #expect(plain.par == 1)
    #expect(throws: Campaign.Invalid.self) { try Campaign.parse(source, id: "demo") }
    for header in ["status: preview", "bogus: 7", "whiteout: yes", "goal_requires: missing",
                   "ridges: 2,1,Z", "ridges: 2,1,U", "ridges: 2,1,D; 2,1,D",
                   "blocks: 4,1", "blocks: 2,2; 2,2", "blocks: -1,2",
                   "currents: 2,2,R; 3,2,L", "currents: 2,2,R\nrunes: star@2,2",
                   "gates: a@2,2", "toggle_switches: a@2,2\ngates: b@3,2"] {
        let bad = source.replacingOccurrences(of: "---", with: header + "\n---")
        #expect(throws: Campaign.Invalid.self, "\(header)") { try load(bad) }
    }
    for (key, value) in [("optimal_routes: 1", "optimal_routes: 2"), ("max_traps: 0", "max_traps: -1")] {
        let bad = source.replacingOccurrences(of: key, with: value)
        #expect(throws: Campaign.Invalid.self) { try load(bad) }
    }
}

@Test func everyCourseOffersAChoiceAndFirstGustTeachesTurning() throws {
    let courses = try catalog()
    for course in courses {
        let path = try #require(course.solution(from: course.initial))
        var seen = Set<PuzzleState>()
        var current = course.initial
        var choices = 0
        var turns = 0
        for d in path {
            seen.insert(current)
            let fresh = Set(Direction.allCases.compactMap { direction -> PuzzleState? in
                let action = course.slide(from: current, toward: direction)
                return action.failed || !action.moved || seen.contains(action.state) ? nil : action.state
            })
            if fresh.count >= 2 { choices += 1 }
            let slide = course.slide(from: current, toward: d)
            let segments = zip([current.position] + slide.path, slide.path)
            if segments.contains(where: { $0.next(d) != $1 }) { turns += 1 }
            current = slide.state
        }
        #expect(choices >= 1, "\(course.id) has no decision on its shortest route")
        if course.chapterID == "summit" { #expect(choices >= 6) }
        if course.id == "current_first_gust" { #expect(turns == 1) }
    }
}
