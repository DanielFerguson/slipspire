import Foundation

// Classify the current displacement from touch-down. The final sample decides
// the move, even when the player has previewed several alternatives.
struct Swipe: Equatable {
    let attempt: UUID
    let count: Int
    private(set) var direction: Direction?

    init(attempt: UUID, count: Int) {
        self.attempt = attempt
        self.count = count
    }

    mutating func update(dx: Double, dy: Double, sensitivity: Sensitivity) {
        direction = Direction.swipe(dx: dx, dy: dy, threshold: sensitivity.distance)
    }

    func selected(in attempt: UUID, count: Int) -> Direction? {
        guard self.attempt == attempt, self.count == count else { return nil }
        return direction
    }
}
