#if DEBUG
/// Each rehearsal starts from a real course and replays ordinary moves.
/// The caller supplies the last input through the same controls as normal play.
enum PracticeScene: String, CaseIterable, Identifiable, Sendable {
    case wall, crystal, powder, ridge, wind, push, crack, fall
    case pressure, toggle, rune, seal, undo, whiteout
    case perfect, chapter, summit

    var id: String { rawValue }
    var title: String { plan.title }
    var symbol: String { plan.symbol }
    var courseID: String { plan.courseID }
    var direction: Direction? { plan.direction }
    var instruction: String { plan.instruction }
    var whiteout: Bool { self == .whiteout }

    func setup(in course: Course) -> Attempt {
        precondition(course.id == courseID)
        var run = Attempt(course, whiteout: whiteout)
        let prefix: [Direction]
        switch self {
        case .perfect, .chapter, .summit:
            // Stay one glide from par even if an earlier part of the route changes.
            let route = course.solution(from: course.initial) ?? []
            prefix = Array(route.dropLast())
        default:
            prefix = plan.prefix
        }
        for move in prefix {
            let advanced = run.move(move)
            precondition(advanced && !run.won && run.count > 0, "Invalid rehearsal for \(id)")
        }
        return run
    }

    private struct Plan {
        let title: String
        let symbol: String
        let courseID: String
        var prefix: [Direction] = []
        let direction: Direction?
        let instruction: String
    }

    private var plan: Plan {
        switch self {
        case .wall:
            Plan(title: "Wall bump", symbol: "arrow.up.to.line", courseID: "first_glide",
                 direction: .up, instruction: "Glide up to bump the wall.")
        case .crystal:
            Plan(title: "Crystal impact", symbol: "diamond.fill", courseID: "white_horizon",
                 direction: .left, instruction: "Glide left into the crystal.")
        case .powder:
            Plan(title: "Powder landing", symbol: "cloud.snow.fill", courseID: "powder_deep_powder",
                 prefix: [.right], direction: .down, instruction: "Glide down into the snow.")
        case .ridge:
            Plan(title: "Ridge stop", symbol: "chevron.up", courseID: "ridge_low_side",
                 direction: .down, instruction: "Glide down to stop at the ridge.")
        case .wind:
            Plan(title: "Wind turn", symbol: "wind", courseID: "current_bent_line",
                 prefix: [.right], direction: .up, instruction: "Glide up and let the wind turn you left.")
        case .push:
            Plan(title: "Block push", symbol: "cube.fill", courseID: "shifting_twin_shift",
                 prefix: [.down, .down, .left, .down], direction: .up,
                 instruction: "Glide up to send the block across the ice.")
        case .crack:
            Plan(title: "Fresh cracks", symbol: "bolt.fill", courseID: "fracture_fault_line",
                 prefix: [.right], direction: .up, instruction: "Glide up across two fresh ice tiles.")
        case .fall:
            Plan(title: "Ice break", symbol: "arrow.down.circle.fill", courseID: "fracture_fault_line",
                 prefix: [.right, .up], direction: .down, instruction: "Glide down to break through the ice.")
        case .pressure:
            Plan(title: "Pressure plate", symbol: "circle.circle.fill", courseID: "mechanism_weight_of_snow",
                 direction: .right, instruction: "Glide right to hold the gate open.")
        case .toggle:
            Plan(title: "Gate lever", symbol: "switch.2", courseID: "mechanism_latching_light",
                 direction: .left, instruction: "Glide left to switch the gate on.")
        case .rune:
            Plan(title: "First rune", symbol: "sparkle", courseID: "mechanism_twin_seal",
                 prefix: [.right], direction: .down, instruction: "Glide down to collect the first rune.")
        case .seal:
            Plan(title: "Seal opening", symbol: "lock.open.fill", courseID: "mechanism_twin_seal",
                 prefix: [.right, .down, .up, .left, .down, .left], direction: .down,
                 instruction: "Glide down to lift the seal with the last rune.")
        case .undo:
            Plan(title: "Undo two turns", symbol: "arrow.uturn.backward", courseID: "current_crossdraft",
                 prefix: [.down, .left], direction: nil, instruction: "Tap Undo to reverse both wind turns.")
        case .whiteout:
            Plan(title: "Whiteout", symbol: "snowflake", courseID: "current_white_wind",
                 prefix: [.up, .right, .up], direction: .right,
                 instruction: "Glide right to trace a return path in the fog.")
        case .perfect:
            Plan(title: "Perfect clear", symbol: "star.fill", courseID: "goal_glide",
                 direction: .left, instruction: "Glide left to earn all three stars.")
        case .chapter:
            Plan(title: "Chapter finish", symbol: "flag.fill", courseID: "white_horizon",
                 direction: .right, instruction: "Glide right to finish Foundation.")
        case .summit:
            Plan(title: "Summit finale", symbol: "mountain.2.fill", courseID: "summit_first_light",
                 direction: .right, instruction: "Glide right to reach the last beacon.")
        }
    }
}
#endif
