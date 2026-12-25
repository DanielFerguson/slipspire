import Foundation

struct Attempt: Sendable {
    // Persist inputs rather than an untrusted board snapshot. Replaying them also
    // rebuilds the full undo stack after the app is terminated.
    struct Bookmark: Codable, Equatable, Sendable {
        let id: String
        let moves: [Direction]
        let clean: Bool
        let assisted: Bool
        let whiteout: Bool

        init(id: String, moves: [Direction], clean: Bool, assisted: Bool = false, whiteout: Bool = false) {
            self.id = id
            self.moves = moves
            self.clean = clean
            self.assisted = assisted
            self.whiteout = whiteout
        }

        init(from decoder: Decoder) throws {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            id = try fields.decode(String.self, forKey: .id)
            moves = try fields.decode([Direction].self, forKey: .moves)
            clean = try fields.decode(Bool.self, forKey: .clean)
            // v1 stored moves but no reveal history. Only a fresh start can
            // still earn Solo when that history is missing.
            assisted = try fields.decodeIfPresent(Bool.self, forKey: .assisted) ?? !moves.isEmpty
            whiteout = try fields.decodeIfPresent(Bool.self, forKey: .whiteout) ?? false
        }
    }

    let course: Course
    private(set) var state: PuzzleState
    private(set) var clean = true
    private(set) var assisted = false
    private(set) var whiteout: Bool
    private var history: [(before: PuzzleState, direction: Direction)] = []

    init(_ course: Course, whiteout: Bool = false) {
        self.course = course
        state = course.initial
        self.whiteout = whiteout && course.whiteout
    }

    init?(restoring bookmark: Bookmark, on course: Course) {
        guard course.id == bookmark.id, !bookmark.whiteout || course.whiteout else { return nil }
        self.init(course, whiteout: bookmark.whiteout)
        for direction in bookmark.moves {
            // Blocked inputs, falls and wins never appear in a saved history.
            guard move(direction), count > 0, !won else { return nil }
        }
        clean = bookmark.clean
        assisted = bookmark.assisted
    }

    var position: Square { state.position }
    var count: Int { history.count }
    var won: Bool { state.won }
    var lastDirection: Direction? { history.last?.direction }
    // Whiteout restores the traversed cells as well as the landing points.
    // Derive them only when opening the board, including turns in currents.
    var visited: Set<Square> {
        var cells: Set<Square> = [course.start, position]
        for step in history {
            cells.formUnion(course.slide(from: step.before, toward: step.direction).path)
        }
        return cells
    }

    var bookmark: Bookmark {
        Bookmark(id: course.id, moves: history.map(\.direction), clean: clean,
                 assisted: assisted, whiteout: whiteout)
    }

    func destination(_ direction: Direction) -> Square {
        course.slide(from: state, toward: direction).state.position
    }

    @discardableResult mutating func move(_ direction: Direction) -> Bool {
        guard !won else { return false }
        let slide = course.slide(from: state, toward: direction)
        guard slide.moved else { return false }
        if slide.failed {
            restart()
        } else {
            history.append((state, direction))
            state = slide.state
        }
        return true
    }

    mutating func reveal() {
        guard !won else { return }
        assisted = true
    }

    mutating func setWhiteout(_ enabled: Bool) {
        guard count == 0, clean, !assisted, !won else { return }
        whiteout = enabled && course.whiteout
    }

    mutating func undo() {
        guard !won, let step = history.popLast() else { return }
        state = step.before
        clean = false
    }

    mutating func restart() {
        guard !won else { return }
        self = Attempt(course, whiteout: whiteout)
    }
}

struct Record: Codable, Equatable, Sendable {
    let best: Int
    let clean: Bool
    let unassisted: Bool
    let whiteout: Bool

    init(best: Int, clean: Bool, unassisted: Bool = true, whiteout: Bool = false) {
        self.best = best
        self.clean = clean
        self.unassisted = unassisted
        self.whiteout = whiteout
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        best = try fields.decode(Int.self, forKey: .best)
        clean = try fields.decode(Bool.self, forKey: .clean)
        // Previous versions didn't track reveals. Keep the stars, but don't
        // infer an unassisted solve from a clean one.
        unassisted = (try? fields.decode(Bool.self, forKey: .unassisted)) ?? false
        whiteout = (try? fields.decode(Bool.self, forKey: .whiteout)) ?? false
    }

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
    var whiteout = false
}

extension Options {
    init(from decoder: Decoder) throws {
        self.init()
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        sound = (try? fields.decode(Bool.self, forKey: .sound)) ?? sound
        haptics = (try? fields.decode(Bool.self, forKey: .haptics)) ?? haptics
        reducedMotion = (try? fields.decode(Bool.self, forKey: .reducedMotion)) ?? reducedMotion
        showArrows = (try? fields.decode(Bool.self, forKey: .showArrows)) ?? showArrows
        sensitivity = (try? fields.decode(Sensitivity.self, forKey: .sensitivity)) ?? sensitivity
        whiteout = (try? fields.decode(Bool.self, forKey: .whiteout)) ?? whiteout
    }
}

struct Progress: Codable, Equatable, Sendable {
    private enum CodingKeys: String, CodingKey { case records, bookmarks, activeID, options }
    // Retain the IDs of unreadable entries until validation. An absent entry
    // means the run was cleared and must never be resurrected from a backup.
    private var damagedBookmarks: Set<String> = []
    private(set) var records: [String: Record] = [:]
    private(set) var bookmarks: [String: Attempt.Bookmark] = [:]
    private(set) var activeID: String?
    var options = Options()

    var bookmark: Attempt.Bookmark? { activeID.flatMap { bookmarks[$0] } }

    mutating func save(_ run: Attempt) {
        let id = run.course.id
        guard run.won else {
            bookmarks[id] = run.bookmark
            activeID = id
            return
        }
        bookmarks[id] = nil
        if activeID == id { activeID = nil }
        let old = records[id]
        let whiteoutClear = old != nil && run.whiteout && !run.assisted
        records[id] = Record(best: min(old?.best ?? run.count, run.count),
                             clean: run.clean || old?.clean == true,
                             unassisted: !run.assisted || old?.unassisted == true,
                             whiteout: whiteoutClear || old?.whiteout == true)
    }

    func firstUncleared(in courses: [Course]) -> Int {
        courses.firstIndex { records[$0.id] == nil } ?? courses.count
    }

    func attempt(for course: Course) -> Attempt? {
        guard let saved = bookmarks[course.id], !saved.whiteout || records[course.id] != nil else { return nil }
        return Attempt(restoring: saved, on: course)
    }

    func resume(in courses: [Course]) -> (Int, Attempt)? {
        let frontier = firstUncleared(in: courses)
        if let activeID, let i = courses.firstIndex(where: { $0.id == activeID }),
           i <= frontier, let saved = attempt(for: courses[i]) {
            return (i, saved)
        }
        // Finishing a replay must not discard a later unfinished course.
        if frontier < courses.count, let saved = attempt(for: courses[frontier]) {
            return (frontier, saved)
        }
        return nil
    }
}

extension Progress {
    // One malformed entry should not invalidate the entire campaign.
    private struct Entry<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) { value = try? T(from: decoder) }
    }

    private enum LegacyKey: String, CodingKey { case bookmark }
    private struct LegacyBookmarkID: Decodable { let id: String }

    init(from decoder: Decoder) throws {
        self.init()
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        records = try fields.decode([String: Entry<Record>].self, forKey: .records).compactMapValues(\.value)
        options = (try? fields.decode(Options.self, forKey: .options)) ?? Options()
        if fields.contains(.bookmarks) {
            let saved = try? fields.decode([String: Entry<Attempt.Bookmark>].self, forKey: .bookmarks)
            bookmarks = saved?.compactMapValues(\.value) ?? [:]
            if let saved { damagedBookmarks = Set(saved.keys).subtracting(bookmarks.keys) }
            activeID = try? fields.decode(String.self, forKey: .activeID)
        } else {
            let legacy = try decoder.container(keyedBy: LegacyKey.self)
            if let saved = try? legacy.decode(Attempt.Bookmark.self, forKey: .bookmark) {
                bookmarks[saved.id] = saved
                activeID = saved.id
            } else if let damaged = try? legacy.decode(LegacyBookmarkID.self, forKey: .bookmark) {
                damagedBookmarks.insert(damaged.id)
                activeID = damaged.id
            }
        }
    }

    // A new crystal can block a v1 move directly or change a landing and
    // invalidate a later move. Preserve the turns up to the first blockage.
    private func legacyPrefix(on course: Course) -> Attempt.Bookmark? {
        guard course.id == "switchback", let saved = bookmarks[course.id],
              saved.id == course.id, !saved.whiteout else { return nil }
        var run = Attempt(course)
        var reachedNewCrystal = false
        for direction in saved.moves {
            let moved = run.move(direction)
            if run.position.next(direction) == Square(x: 6, y: 1) { reachedNewCrystal = true }
            guard run.count > 0, !run.won else { return nil }
            if !moved {
                guard reachedNewCrystal else { return nil }
                return Attempt.Bookmark(id: course.id, moves: run.bookmark.moves, clean: false, assisted: true)
            }
        }
        return nil
    }

    fileprivate mutating func validate(in courses: [Course], backup: Progress?, migrating: Bool) {
        var valid: [String: Record] = [:]
        // Completions accumulate. A damaged record may be recovered from the
        // backup, but a later record must never unlock a skipped course.
        for course in courses {
            let id = course.id
            let candidates = [records[id], backup?.records[id]].compactMap { $0 }
            guard let record = candidates.first(where: { $0.best >= course.par }) else { break }
            valid[id] = Record(best: record.best, clean: record.clean, unassisted: record.unassisted,
                               whiteout: record.whiteout && record.unassisted && course.whiteout)
        }
        records = valid
        var restored: [String: Attempt.Bookmark] = [:]
        for course in courses.prefix(valid.count + 1) {
            let id = course.id
            guard bookmarks[id] != nil || damagedBookmarks.contains(id) else { continue }
            restored[id] = attempt(for: course)?.bookmark
                ?? (migrating ? legacyPrefix(on: course) : nil)
                ?? backup?.attempt(for: course)?.bookmark
        }
        damagedBookmarks.removeAll()
        bookmarks = restored
        if bookmark == nil { activeID = nil }
    }
}

struct ProgressStore {
    let defaults: UserDefaults
    static let key = "slipspire.progress.v2"
    static let legacyKey = "slipspire.foundation.v1"

    private func decode(_ key: String) -> Progress? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Progress.self, from: data)
    }

    func load(courses: [Course]? = nil) -> Progress {
        for key in [Self.key, Self.legacyKey] {
            let primary = decode(key)
            let backup = decode(key + ".backup")
            guard var value = primary ?? backup else { continue }
            let migrating = key == Self.legacyKey
            // Delay conversion until the original moves can be checked.
            if migrating && courses == nil { return value }
            if let courses { value.validate(in: courses, backup: backup, migrating: migrating) }
            // Migrate or repair before the next save so a damaged primary
            // never replaces the usable backup. Leave the v1 keys untouched.
            if migrating || value != primary {
                if let data = try? JSONEncoder().encode(value) {
                    defaults.set(data, forKey: Self.key)
                }
            }
            return value
        }
        return Progress()
    }

    func write(_ value: Progress) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        if let old = defaults.data(forKey: Self.key),
           (try? JSONDecoder().decode(Progress.self, from: old)) != nil {
            defaults.set(old, forKey: Self.key + ".backup")
        }
        defaults.set(data, forKey: Self.key)
    }
}
