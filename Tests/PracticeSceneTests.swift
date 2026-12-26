#if DEBUG
import Foundation
import Testing
@testable import Ice

private func turns(from start: Square, along path: [Square]) throws -> Int {
    var count = 0
    var previous = start
    var heading: Direction?
    for cell in path {
        let next = try #require(Direction.allCases.first { previous.next($0) == cell })
        if let heading, heading != next { count += 1 }
        heading = next
        previous = cell
    }
    return count
}

@Test(arguments: PracticeScene.allCases)
func rehearsalsUseRealMoves(_ scene: PracticeScene) throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    let courses = try Campaign.read(root.appendingPathComponent("App/Courses"))
    let course = try #require(courses.first { $0.id == scene.courseID })
    var run = scene.setup(in: course)
    let before = run.state
    let saved = run.bookmark
    #expect(!run.won && run.clean && !run.assisted)
    #expect(run.whiteout == (scene == .whiteout))
    #expect(Attempt(restoring: saved, on: course)?.state == before)
    #expect(!scene.title.isEmpty && !scene.symbol.isEmpty)

    if scene == .undo {
        #expect(scene.direction == nil && scene.instruction.contains("Undo"))
        let direction = try #require(run.lastDirection)
        run.undo()
        let original = course.slide(from: run.state, toward: direction)
        #expect(original.state == before)
        #expect(run.count == saved.moves.count - 1 && !run.clean)
        let bends = try turns(from: run.position, along: original.path)
        #expect(bends == 2)
        return
    }

    let direction = try #require(scene.direction)
    #expect(scene.instruction.contains("Glide " + direction.rawValue))
    let slide = course.slide(from: before, toward: direction)
    let moved = run.move(direction)
    if scene == .wall {
        #expect(course.walls.contains(before.position.next(direction)))
        #expect(!moved && !slide.moved && run.bookmark == saved)
        return
    }
    try #require(moved && slide.moved)
    if scene == .fall {
        #expect(slide.failure == .fragile && before.cracked.contains(slide.state.position))
        #expect(run.state == course.initial && run.count == 0)
        return
    }
    try #require(!slide.failed && run.state == slide.state)
    #expect(run.count == saved.moves.count + 1)
    let victory = [.perfect, .chapter, .summit].contains(scene)
    #expect(run.won == victory)
    if victory {
        #expect(run.position == course.goal && run.count == course.par)
        #expect(run.clean && !run.assisted)
    }
    switch scene {
    case .crystal:
        #expect(course.crystals.contains(run.position.next(direction)))
    case .powder:
        #expect(course.powder.contains(run.position))
    case .ridge:
        #expect(course.ridges[run.position]?.contains(direction) == true)
    case .wind:
        let bends = try turns(from: before.position, along: slide.path)
        #expect(bends == 1 && slide.path.contains { course.currents[$0] == .left })
    case .push:
        let crate = try #require(slide.blockOrigin)
        let end = try #require(slide.blockPath.last)
        #expect(slide.path.count > 1 && slide.blockPath.count == 3)
        #expect(before.blocks.contains(crate) && run.position == crate)
        #expect(run.state.blocks == before.blocks.subtracting([crate]).union([end]))
    case .crack:
        #expect(before.cracked.isEmpty && run.state.cracked.count == 2)
        #expect(run.state.cracked == course.fragile.intersection(slide.path))
    case .pressure, .toggle:
        let group = try #require(scene == .pressure ? run.state.pressure : run.state.toggled.first)
        #expect(course.gates.values.contains(group))
        #expect(!before.gateOpen(group) && run.state.gateOpen(group))
        if scene == .pressure { #expect(course.pressureSwitches[run.position] == group) }
        else { #expect(slide.path.contains { course.toggleSwitches[$0] == group }) }
    case .rune, .seal:
        #expect(!course.goalActive(before))
        #expect(run.state.collected.subtracting(before.collected).count == 1)
        #expect(run.state.collected.count == (scene == .rune ? 1 : 2))
        #expect(course.goalActive(run.state) == (scene == .seal))
    case .whiteout:
        #expect(course.whiteout && !saved.moves.isEmpty)
        #expect(slide.path.contains(before.position))
        #expect(run.visited.isSuperset(of: slide.path))
    case .perfect:
        #expect(courses.last(where: { $0.chapterID == course.chapterID })?.id != course.id)
    case .chapter:
        #expect(course.chapterID == "foundation")
        #expect(courses.last(where: { $0.chapterID == course.chapterID })?.id == course.id)
        #expect(courses.last?.id != course.id)
    case .summit:
        #expect(courses.last?.id == course.id)
    case .wall, .fall, .undo:
        Issue.record("Expected a blocked, failed or reversed glide")
    }
}
#endif
