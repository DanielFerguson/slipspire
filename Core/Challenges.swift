extension Attempt {
    // A clue suggests a landmark or a planning question. Only the separate
    // reveal action provides the player's next input and affects Solo.
    func clue(_ route: [Direction]) -> String {
        guard let first = route.first else { return course.hint }
        if count == 0 { return course.hint }
        let next = course.slide(from: state, toward: first)
        let end = next.state.position
        if next.state.won { return "The beacon is within one glide. Trace the whole line." }
        if next.state.collected != state.collected { return "A rune is within reach on this glide." }
        if next.state.toggled != state.toggled { return "It’s time to change the gate. Look for the lever." }
        if next.state.pressure != nil { return "Try to finish your glide on a pressure plate." }
        if !next.blockPath.isEmpty { return "A push can put you where the block is now." }
        if course.powder.contains(end) { return "Let the snow catch you before the wall." }
        if next.path.contains(where: { course.currents[$0] != nil }) {
            return "Trace a line through the wind before you lift your finger."
        }
        if !next.state.cracked.isSubset(of: state.cracked) { return "One fresh sheet of ice can carry you across." }
        if route.count == 2 && course.goalActive(next.state) {
            if end.y == course.goal.y { return "Set up a finish on the beacon’s row." }
            if end.x == course.goal.x { return "Line up with the beacon’s column." }
        }
        if end.distance(to: course.goal) > position.distance(to: course.goal) {
            return "The next stop takes you farther from the beacon."
        }
        if course.ridges[end] != nil { return "A raised edge can act like a wall." }
        if course.crystals.contains(end.next(first)) { return "Use a crystal to stop short of the edge." }
        if end.x == 1 || end.x == course.width - 2 { return "Look for a landing against a side wall." }
        if end.y == 1 || end.y == course.height - 2 { return "Try a landing on the top or bottom edge." }
        return "A route from here takes \(route.count) more glides."
    }

    var instruction: String {
        if whiteout { return "Whiteout · Remember the path beyond the light." }
        if count == 0 {
            switch course.id {
            case "first_glide": return "Swipe right to the beacon. It stops you as you pass."
            case "goal_glide": return "Glide until a wall or crystal stops you."
            case "first_drift": return "Can you find both three-move routes?"
            case "brake_line": return "Stop just before a crystal to set up your next turn."
            case "powder_soft_landing": return "Land on a snowflake to stop in the middle of the ice."
            case "ridge_low_side": return "Follow a chevron to cross. The other side stops you."
            case "current_first_gust": return "Ride into the wind and the arrow takes over."
            case "shifting_first_push": return "Hit a purple block to send it sliding. You take its place."
            case "mechanism_weight_of_snow": return "Land on the plate to open the gate for one glide."
            case "mechanism_latching_light": return "Each pass over the lever opens or shuts its gate."
            case "mechanism_first_rune": return "Catch the golden rune to unseal the beacon."
            default: break
            }
        }
        if !course.goalActive(state) {
            let left = course.goalRequires.subtracting(state.collected).count
            return "Collect \(left == 1 ? (course.runes.count == 1 ? "the rune" : "the last rune") : "both runes") to open the seal."
        }
        if !course.fragile.isEmpty && state.cracked.isEmpty { return "Cross fragile ice once. A second pass breaks it and restarts." }
        if !state.cracked.isEmpty { return "Cross fresh ice once. Avoid the cracks." }
        if !state.blocks.isEmpty { return "Push a block to take its place." }
        if !course.gates.isEmpty {
            return course.gates.values.contains(where: state.gateOpen)
                ? "Gate open. Trace your way through." : "Find the switch that opens the gate."
        }
        if count > 0 && count >= course.par { return "Keep going. You can still earn the Clear star." }
        switch course.chapterID {
        case "currents": return "The wind turns your glide. Each swipe costs one move."
        case "ridges": return "Cross the low side. The raised edge stops you."
        case "powder": return "Snow stops you on the tile. Crystals stop you before it."
        case "summit": return "Trace the whole glide before you commit."
        default: return "Hold a swipe to preview. Slide back to cancel."
        }
    }
}
