// Explore every legal non-failing transition once. Work backwards from every
// winning state to assign each predecessor its shortest exit and count ties.
struct RouteIndex: Sendable {
    private struct Edge: Sendable {
        let direction: Direction
        let destination: Int
    }
    private var ids: [PuzzleState: Int] = [:]
    private var next: [Edge?] = []
    private(set) var optimalRoutes = 0
    private(set) var traps = 0
    private(set) var hasCurrentLoop = false
    var reachableStates: Int { ids.count }

    init() {}

    init(course: Course) {
        var states = [course.initial]
        var indexes = [course.initial: 0]
        var outgoing: [[Edge]] = []
        var incoming: [[Int]] = [[]]
        var goals: [Int] = []
        var head = 0
        while head < states.count {
            let state = states[head]
            var edges: [Edge] = []
            if state.won {
                goals.append(head)
            } else {
                // Match the Godot authoring tool's direction order for ties.
                for direction in [Direction.right, .left, .down, .up] {
                    let slide = course.slide(from: state, toward: direction)
                    if slide.failure == .loop { hasCurrentLoop = true }
                    guard slide.moved, !slide.failed, slide.state != state else { continue }
                    let target = indexes[slide.state] ?? states.count
                    if target == states.count {
                        // Bound work on malformed content. The bundled boards
                        // are two orders of magnitude below this limit.
                        guard target < 20_000 else { return }
                        indexes[slide.state] = target
                        states.append(slide.state)
                        incoming.append([])
                    }
                    edges.append(Edge(direction: direction, destination: target))
                    incoming[target].append(head)
                }
            }
            outgoing.append(edges)
            head += 1
        }

        var distance = Array(repeating: -1, count: states.count)
        var counts = Array(repeating: 0, count: states.count)
        var choices = Array<Edge?>(repeating: nil, count: states.count)
        var queue = goals
        for goal in goals {
            distance[goal] = 0
            counts[goal] = 1
        }
        head = 0
        while head < queue.count {
            let current = queue[head]
            head += 1
            for previous in incoming[current] where distance[previous] == -1 {
                distance[previous] = distance[current] + 1
                queue.append(previous)
            }
            for edge in outgoing[current] where distance[edge.destination] == distance[current] - 1 {
                if choices[current] == nil { choices[current] = edge }
                let (total, overflow) = counts[current].addingReportingOverflow(counts[edge.destination])
                guard !overflow else { return }
                counts[current] = total
            }
        }
        ids = indexes
        next = choices
        optimalRoutes = counts[0]
        traps = states.count - queue.count
    }

    func solution(from state: PuzzleState) -> [Direction]? {
        guard var index = ids[state] else { return nil }
        if state.won { return [] }
        guard next[index] != nil else { return nil }
        var result: [Direction] = []
        while let step = next[index] {
            result.append(step.direction)
            index = step.destination
        }
        return result
    }
}
