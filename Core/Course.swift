import Foundation

struct Square: Hashable, Codable, Sendable {
    let x: Int
    let y: Int

    func next(_ d: Direction) -> Square {
        switch d {
        case .up: Square(x: x, y: y - 1)
        case .right: Square(x: x + 1, y: y)
        case .down: Square(x: x, y: y + 1)
        case .left: Square(x: x - 1, y: y)
        }
    }

    func distance(to point: Square) -> Int {
        abs(point.x - x) + abs(point.y - y)
    }
}

enum Direction: String, CaseIterable, Codable, Sendable {
    case up, right, down, left

    static func swipe(dx: Double, dy: Double, threshold: Double) -> Direction? {
        let horizontal = abs(dx), vertical = abs(dy)
        guard hypot(dx, dy) >= threshold,
              max(horizontal, vertical) >= 1.25 * min(horizontal, vertical) else { return nil }
        if horizontal > vertical { return dx < 0 ? .left : .right }
        return dy < 0 ? .up : .down
    }
}

struct PuzzleState: Hashable, Codable, Sendable {
    var position: Square
    var won = false
    var blocks: Set<Square> = []
    var cracked: Set<Square> = []
    var toggled: Set<String> = []
    var collected: Set<String> = []
    var pressure: String?

    func gateOpen(_ group: String) -> Bool {
        pressure == group || toggled.contains(group)
    }
}

struct Slide: Equatable, Sendable {
    enum Failure: Sendable { case fragile, loop }

    var state: PuzzleState
    var path: [Square] = []
    var blockOrigin: Square?
    var blockPath: [Square] = []
    var failure: Failure?
    var moved: Bool { !path.isEmpty }
    var failed: Bool { failure != nil }
}

struct Course: Identifiable, Sendable {
    let id: String
    let name: String
    let hint: String
    let par: Int
    let width: Int
    let height: Int
    let start: Square
    let goal: Square
    let walls: Set<Square>
    let crystals: Set<Square>
    let chapter: String
    let chapterID: String
    let isPreview: Bool
    let whiteout: Bool
    let powder: Set<Square>
    let fragile: Set<Square>
    let ridges: [Square: Set<Direction>]
    let currents: [Square: Direction]
    let pressureSwitches: [Square: String]
    let toggleSwitches: [Square: String]
    let gates: [Square: String]
    let runes: [Square: String]
    let goalRequires: Set<String>
    let initial: PuzzleState
    private var routes = RouteIndex()

    var optimalRoutes: Int { routes.optimalRoutes }
    var traps: Int { routes.traps }
    var reachableStates: Int { routes.reachableStates }
    var hasCurrentLoop: Bool { routes.hasCurrentLoop }

    init(id: String, name: String, hint: String, par: Int, width: Int, height: Int,
         start: Square, goal: Square, walls: Set<Square>, crystals: Set<Square>,
         chapter: String = "Foundation", chapterID: String = "foundation",
         isPreview: Bool = false, whiteout: Bool = false,
         powder: Set<Square> = [], fragile: Set<Square> = [],
         ridges: [Square: Set<Direction>] = [:], currents: [Square: Direction] = [:],
         blocks: Set<Square> = [], pressureSwitches: [Square: String] = [:],
         toggleSwitches: [Square: String] = [:], gates: [Square: String] = [:],
         runes: [Square: String] = [:], goalRequires: Set<String> = []) {
        self.id = id
        self.name = name
        self.hint = hint
        self.par = par
        self.width = width
        self.height = height
        self.start = start
        self.goal = goal
        self.walls = walls
        self.crystals = crystals
        self.chapter = chapter
        self.chapterID = chapterID
        self.isPreview = isPreview
        self.whiteout = whiteout
        self.powder = powder
        self.fragile = fragile
        self.ridges = ridges
        self.currents = currents
        self.pressureSwitches = pressureSwitches
        self.toggleSwitches = toggleSwitches
        self.gates = gates
        self.runes = runes
        self.goalRequires = goalRequires
        initial = PuzzleState(position: start, blocks: blocks)
        routes = RouteIndex(course: self)
    }

    func goalActive(_ state: PuzzleState) -> Bool { goalRequires.isSubset(of: state.collected) }

    private func blocked(_ p: Square, in state: PuzzleState) -> Bool {
        if !(0..<width).contains(p.x) || !(0..<height).contains(p.y)
            || walls.contains(p) || crystals.contains(p) || state.blocks.contains(p) { return true }
        if let group = gates[p] { return !state.gateOpen(group) }
        return false
    }

    // A pushed block keeps its incoming heading and ignores surface triggers.
    // It cannot cover the beacon. The player stops on the block's former cell.
    private func push(_ origin: Square, toward d: Direction, result: inout Slide) {
        var p = origin
        while ridges[p]?.contains(d) != true {
            let next = p.next(d)
            guard next != goal, !blocked(next, in: result.state) else { break }
            result.blockPath.append(next)
            p = next
        }
        guard p != origin else { return }
        result.blockOrigin = origin
        result.state.blocks.remove(origin)
        result.state.blocks.insert(p)
        result.state.position = origin
        result.path.append(origin)
    }

    private struct Heading: Hashable {
        let state: PuzzleState
        let direction: Direction
    }

    // Previews, play and the solver use this same transition. A failed move's
    // path includes the failure cell so the caller can animate before resetting.
    func slide(from origin: PuzzleState, toward direction: Direction) -> Slide {
        var result = Slide(state: origin)
        guard !origin.won, !blocked(origin.position, in: origin) else { return result }
        var d = direction
        var seen = Set<Heading>()
        var freshCracks = Set<Square>()
        while true {
            let p = result.state.position
            if !currents.isEmpty {
                let heading = Heading(state: result.state, direction: d)
                if !seen.insert(heading).inserted || seen.count > max(64, width * height * 24) {
                    result.failure = .loop
                    return result
                }
            }
            if ridges[p]?.contains(d) == true { break }
            let next = p.next(d)
            if result.state.blocks.contains(next) {
                push(next, toward: d, result: &result)
                break
            }
            if blocked(next, in: result.state) { break }
            result.state.position = next
            result.path.append(next)
            if fragile.contains(next) {
                if origin.cracked.contains(next) {
                    result.failure = .fragile
                    return result
                }
                freshCracks.insert(next)
            }
            if let group = toggleSwitches[next] {
                if !result.state.toggled.insert(group).inserted { result.state.toggled.remove(group) }
            }
            if let rune = runes[next] { result.state.collected.insert(rune) }
            if next == goal && goalActive(result.state) {
                result.state.won = true
                break
            }
            if powder.contains(next) { break }
            if let turn = currents[next] { d = turn }
        }
        if result.moved {
            // Fresh fractures and pressure change only at the end of a slide.
            result.state.cracked.formUnion(freshCracks)
            result.state.pressure = pressureSwitches[result.state.position]
        }
        return result
    }

    func solution(from state: PuzzleState) -> [Direction]? { routes.solution(from: state) }

    // Only the published, stateless Foundation courses can be described by position alone.
    func glide(from origin: Square, toward direction: Direction) -> Square {
        slide(from: PuzzleState(position: origin, won: origin == goal), toward: direction).state.position
    }

    func solution(from origin: Square) -> [Direction]? {
        solution(from: PuzzleState(position: origin, won: origin == goal))
    }
}
