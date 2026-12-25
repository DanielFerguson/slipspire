import Foundation

struct Attempt: Sendable {
    struct Bookmark: Codable, Equatable, Sendable {
        let id: String
        let moves: [Direction]
        let clean: Bool
    }

    let course: Course
    private(set) var position: Square
    private(set) var clean = true
    private var path: [(from: Square, direction: Direction)] = []

    init(_ course: Course) {
        self.course = course
        position = course.start
    }

    init?(restoring bookmark: Bookmark, on course: Course) {
        guard course.id == bookmark.id else { return nil }
        self.init(course)
        for d in bookmark.moves {
            guard move(d), !won else { return nil }
        }
        clean = bookmark.clean
    }

    var count: Int { path.count }
    var won: Bool { position == course.goal }
    var bookmark: Bookmark { Bookmark(id: course.id, moves: path.map(\.direction), clean: clean) }

    func destination(_ direction: Direction) -> Square {
        course.glide(from: position, toward: direction)
    }

    @discardableResult mutating func move(_ direction: Direction) -> Bool {
        let next = destination(direction)
        guard next != position else { return false }
        path.append((position, direction))
        position = next
        return true
    }

    mutating func undo() {
        guard !won, let step = path.popLast() else { return }
        position = step.from
        clean = false
    }

    mutating func restart() {
        guard !won else { return }
        path.removeAll()
        position = course.start
        clean = false
    }
}

struct Record: Codable, Equatable, Sendable {
    let best: Int
    let clean: Bool

    func medals(_ course: Course) -> Int {
        1 + (best <= course.par ? 1 : 0) + (clean ? 1 : 0)
    }
}

enum Sensitivity: String, CaseIterable, Codable, Sendable {
    case low, standard, high
    var distance: Double {
        switch self {
        case .low: 38
        case .standard: 24
        case .high: 14
        }
    }
}

struct Options: Codable, Equatable, Sendable {
    var sound = true
    var haptics = true
    var reducedMotion = false
    var showArrows = false
    var sensitivity = Sensitivity.standard
}

struct Progress: Codable, Equatable, Sendable {
    private(set) var records: [String: Record] = [:]
    private(set) var bookmark: Attempt.Bookmark?
    var options = Options()

    mutating func save(_ run: Attempt) {
        guard run.won else {
            bookmark = run.bookmark
            return
        }
        bookmark = nil
        let old = records[run.course.id]
        records[run.course.id] = Record(best: min(old?.best ?? run.count, run.count),
                                        clean: run.clean || old?.clean == true)
    }

    func firstUncleared(in courses: [Course]) -> Int {
        courses.firstIndex { records[$0.id] == nil } ?? courses.count
    }

    func resume(in courses: [Course]) -> (Int, Attempt)? {
        guard let bookmark, let index = courses.firstIndex(where: { $0.id == bookmark.id }),
              index <= firstUncleared(in: courses),
              let attempt = Attempt(restoring: bookmark, on: courses[index]) else { return nil }
        return (index, attempt)
    }
}

struct ProgressStore {
    let defaults: UserDefaults
    private let key = "slipspire.foundation.v1"

    func load() -> Progress {
        for name in [key, key + ".backup"] {
            if let data = defaults.data(forKey: name),
               let progress = try? JSONDecoder().decode(Progress.self, from: data) { return progress }
        }
        return Progress()
    }

    func write(_ value: Progress) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        if let old = defaults.data(forKey: key),
           (try? JSONDecoder().decode(Progress.self, from: old)) != nil {
            defaults.set(old, forKey: key + ".backup")
        }
        defaults.set(data, forKey: key)
    }
}
