import Foundation

struct Square: Hashable, Sendable {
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

    func glide(from origin: Square, toward direction: Direction) -> Square {
        var p = origin
        while p != goal {
            let next = p.next(direction)
            guard (0..<width).contains(next.x), (0..<height).contains(next.y),
                  !walls.contains(next), !crystals.contains(next) else { break }
            p = next
        }
        return p
    }

    // One transition per swipe. A route's cost is independent of distance travelled.
    func solution(from origin: Square) -> [Direction]? {
        var queue: [(Square, [Direction])] = [(origin, [])]
        var seen: Set<Square> = [origin]
        var index = 0
        while index < queue.count {
            let (p, route) = queue[index]
            if p == goal { return route }
            index += 1
            for direction in Direction.allCases {
                let next = glide(from: p, toward: direction)
                if seen.insert(next).inserted { queue.append((next, route + [direction])) }
            }
        }
        return nil
    }
}

enum Campaign {
    enum Invalid: Error { case manifest, course(String) }

    static func read(_ directory: URL) throws -> [Course] {
        let manifest = try String(contentsOf: directory.appendingPathComponent("foundation.icepack"), encoding: .utf8)
        let parts = manifest.components(separatedBy: "\n---\n")
        guard parts.count == 2, parts[0].hasPrefix("schema: ice-pack/1\nid: foundation\n") else {
            throw Invalid.manifest
        }
        let ids = parts[1].split(whereSeparator: \.isNewline).map(String.init)
        guard ids.count == 12, Set(ids).count == ids.count else { throw Invalid.manifest }
        return try ids.enumerated().map { offset, id in
            let file = String(format: "%02d_", offset + 1) + id + ".ice"
            let source = try String(contentsOf: directory.appendingPathComponent(file), encoding: .utf8)
            return try parse(source, id: id)
        }
    }

    static func parse(_ source: String, id: String) throws -> Course {
        let parts = source.components(separatedBy: "\n---\n")
        guard parts.count == 2 else { throw Invalid.course(id) }
        var info: [String: String] = [:]
        for line in parts[0].split(separator: "\n") {
            let fields = line.components(separatedBy: ": ")
            guard fields.count >= 2, info[fields[0]] == nil else { throw Invalid.course(id) }
            info[fields[0]] = fields.dropFirst().joined(separator: ": ")
        }
        let rows = parts[1].trimmingCharacters(in: .newlines).components(separatedBy: "\n")
        guard info["schema"] == "ice-level/1", info["status"] == "published", info["id"] == id,
              let name = info["name"], !name.isEmpty, let hint = info["hint"], !hint.isEmpty,
              let par = Int(info["expect_moves"] ?? ""), par > 0,
              let width = rows.first?.count, (3...10).contains(width), (3...10).contains(rows.count),
              rows.first == String(repeating: "#", count: width), rows.last == rows.first,
              rows.allSatisfy({ $0.count == width && $0.first == "#" && $0.last == "#" }) else { throw Invalid.course(id) }

        var start: Square?, goal: Square?
        var walls: Set<Square> = [], crystals: Set<Square> = []
        for (y, row) in rows.enumerated() {
            for (x, cell) in row.enumerated() {
                let p = Square(x: x, y: y)
                switch cell {
                case "#" : walls.insert(p)
                case "O" : crystals.insert(p)
                case "S" where start == nil: start = p
                case "G" where goal == nil: goal = p
                case "." : break
                default: throw Invalid.course(id)
                }
            }
        }
        guard let start, let goal else { throw Invalid.course(id) }
        let course = Course(id: id, name: name, hint: hint, par: par, width: width, height: rows.count,
                            start: start, goal: goal, walls: walls, crystals: crystals)
        guard course.solution(from: start)?.count == par else { throw Invalid.course(id) }
        return course
    }
}
