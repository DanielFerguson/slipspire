// All times are seconds since the flight began. Progress indexes the full
// polyline, including its origin, so turning at a current never restarts easing.
struct GlideTiming: Sendable {
    struct Sample: Equatable, Sendable {
        let player: Double
        let crate: Double
        let anticipation: Double
        let finish: Double
        let playerFinish: Double
    }

    let duration: Double
    let impactTime: Double
    var playerImpactTime: Double { undo ? impactTime : playerStop }

    private let undo: Bool
    private let steps: Int
    private let crateSteps: Double
    private let windup: Double
    private let contact: Double
    private let playerStop: Double

    init(slide: Slide, undo: Bool, reduced: Bool) {
        self.undo = undo
        steps = slide.path.count
        crateSteps = Double(slide.blockPath.count)
        guard slide.moved, !reduced else {
            windup = 0
            contact = 0
            playerStop = 0
            impactTime = 0
            duration = 0
            return
        }

        let scale = undo ? 0.68 : 1.0
        windup = undo ? 0 : 0.032
        let approach = Double(steps) - (crateSteps > 0 ? 1 : 0)
        let travel = approach > 0 ? 0.052 + 0.037 * approach : 0
        contact = windup + travel * scale

        // Transfer momentum at contact. A block already adjacent to the
        // player gets a standing push. Cap its speed after long approaches.
        let speed = travel > 0 ? min(19, 1.05 * approach / travel) : 16
        impactTime = contact + 1.4 * crateSteps / speed * scale
        playerStop = crateSteps > 1 ? contact + 2 / speed * scale : impactTime
        duration = impactTime + (slide.failed ? 0.34 : (undo ? 0.12 : 0.14))
    }

    func sample(at elapsed: Double) -> Sample {
        if duration == 0 {
            return Sample(player: undo ? 0 : Double(steps), crate: undo ? 0 : crateSteps,
                          anticipation: 0, finish: 1, playerFinish: 1)
        }
        let t = max(0, min(elapsed, duration))
        // Reverse both trajectories on the same clock. On undo the block
        // returns to the skater before they travel back together.
        let clock = undo ? max(0, impactTime - t) : t
        let wind = windup > 0 ? min(1, t / windup) : 0
        let pull = 4 * wind * (1 - wind)
        let approach = Double(steps) - (crateSteps > 0 ? 1 : 0)
        let u = phase(clock, from: windup, to: contact)
        var player = approach * u * u * (1.75 - 0.75 * u)
        var crate = 0.0
        if crateSteps > 0 {
            let v = phase(clock, from: contact, to: impactTime)
            crate = crateSteps * v * (1 + 0.4 * (1 - v))
            // During the final tile both objects start at the same speed.
            // The skater brakes first unless the crate has just one tile.
            let w = phase(clock, from: contact, to: playerStop)
            player += crateSteps == 1 ? crate : w * (2 - w)
        }
        let settle = duration - impactTime
        return Sample(player: player, crate: crate, anticipation: pull * pull,
                      finish: max(0, (t - impactTime) / settle),
                      playerFinish: min(1, max(0, (t - playerImpactTime) / settle)))
    }

    // One-based arrival order, counting tiles traversed rather than straight
    // line distance. Step zero is the origin of this playback direction.
    func time(atStep step: Int) -> Double {
        guard step > 0, duration > 0 else { return 0 }
        guard step < steps else { return playerImpactTime }
        var low = 0.0
        var high = playerImpactTime
        for _ in 0..<24 {
            let mid = (low + high) * 0.5
            let player = sample(at: mid).player
            let distance = undo ? Double(steps) - player : player
            if distance < Double(step) { low = mid }
            else { high = mid }
        }
        return high
    }

    private func phase(_ t: Double, from start: Double, to end: Double) -> Double {
        if t <= start { return 0 }
        if t >= end { return 1 }
        return (t - start) / (end - start)
    }
}
