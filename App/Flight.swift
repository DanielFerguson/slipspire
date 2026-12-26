import Foundation

/// Immutable per-move plan. Sprite positions, reactions and feedback share the
/// same start time even when a current turns the skater, or a crate coasts on.
struct Flight {
    struct Crossing {
        let cell: Square
        let time: Double
    }

    // A chained Whiteout glide may start before the previous landing renders.
    // Reveal its path from the last committed position, never the destination.
    let memory: Set<Square>?
    let origin: PuzzleState
    let slide: Slide
    let isUndo: Bool
    let start: ContinuousClock.Instant
    let timing: GlideTiming
    let route: [Square]
    let crossings: [Crossing]
    let cues: [(time: Double, effect: Feedback.Cue)]
    let contact: Square?

    init(course: Course, origin: PuzzleState, slide: Slide, undo: Bool, reduced: Bool,
         memory: Set<Square>? = nil) {
        self.memory = memory
        self.origin = origin
        self.slide = slide
        isUndo = undo
        let clock = GlideTiming(slide: slide, undo: undo, reduced: reduced)
        timing = clock
        route = [origin.position] + slide.path
        var encounters: [Crossing] = []
        var sounds: [(time: Double, effect: Feedback.Cue)] = []
        if !undo && !reduced {
            var collected = origin.collected
            for (i, p) in slide.path.enumerated() {
                let cue: Feedback.Cue?
                if course.currents[p] != nil { cue = .wind }
                else if course.fragile.contains(p) { cue = .crack }
                else if let rune = course.runes[p] {
                    guard collected.insert(rune).inserted else { continue }
                    cue = .unlock
                } else if course.toggleSwitches[p] != nil { cue = .unlock }
                else if course.ridges[p] != nil { cue = nil }
                else { continue }
                let t = clock.time(atStep: i + 1)
                encounters.append(Crossing(cell: p, time: t))
                if let cue, t < clock.impactTime - 0.085, t - (sounds.last?.time ?? -1) > 0.1 {
                    sounds.append((t, cue))
                }
            }
        }
        crossings = encounters
        cues = sounds
        if !undo, !slide.failed, !slide.state.won, !course.powder.contains(slide.state.position),
           let end = slide.blockPath.last ?? route.last,
           let previous = slide.blockPath.isEmpty ? route.dropLast().last : (slide.blockPath.dropLast().last ?? slide.blockOrigin),
           let direction = Direction.allCases.first(where: { previous.next($0) == end }) {
            contact = end.next(slide.blockPath.isEmpty ? course.currents[end] ?? direction : direction)
        } else {
            contact = nil
        }
        start = .now
    }
}
