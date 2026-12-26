import Foundation

enum Campaign {
    enum Invalid: Error { case manifest, course(String) }

    private struct Pack {
        let id: String
        let name: String
        let count: Int
        var usesPackV2: Bool { id != "foundation" }
    }

    private static let packs = [
        Pack(id: "foundation", name: "Foundation", count: 12),
        Pack(id: "powder", name: "Powder", count: 6),
        Pack(id: "ridges", name: "Ridges", count: 5),
        Pack(id: "currents", name: "Currents", count: 5),
        Pack(id: "shifting", name: "Shifting Blocks", count: 5),
        Pack(id: "fracture", name: "Fracture", count: 5),
        Pack(id: "mechanisms", name: "Mechanisms", count: 7),
        Pack(id: "summit", name: "Summit", count: 6)
    ]

    static func read(_ directory: URL) throws -> [Course] {
        var courses: [Course] = []
        var seen = Set<String>()
        for pack in packs {
            let url = directory.appendingPathComponent(pack.id + ".icepack")
            let manifest = try String(contentsOf: url, encoding: .utf8)
            let (headers, ids) = try document(manifest, error: .manifest)
            var expected = ["schema": pack.usesPackV2 ? "ice-pack/2" : "ice-pack/1",
                            "id": pack.id, "name": pack.usesPackV2 ? pack.name : "Foundation Campaign"]
            if pack.usesPackV2 { expected["status"] = "published" }
            guard headers == expected, ids.count == pack.count else { throw Invalid.manifest }
            let folder = pack.usesPackV2 ? directory.appendingPathComponent(pack.id) : directory
            for (offset, id) in ids.enumerated() {
                guard identifier(id), seen.insert(id).inserted else { throw Invalid.manifest }
                let file = String(format: "%02d_", offset + 1) + id + ".ice"
                let source = try String(contentsOf: folder.appendingPathComponent(file), encoding: .utf8)
                courses.append(try parse(source, id: id, pack: pack, requireCounts: true))
            }
        }
        return courses
    }

    static func parse(_ source: String, id: String, chapterID: String = "foundation") throws -> Course {
        guard let pack = packs.first(where: { $0.id == chapterID }) else { throw Invalid.manifest }
        return try parse(source, id: id, pack: pack, requireCounts: false)
    }

    private static func document(_ source: String, error: Invalid) throws -> ([String: String], [String]) {
        let parts = source.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n---\n")
        guard parts.count == 2 else { throw error }
        var info: [String: String] = [:]
        for line in parts[0].split(separator: "\n") {
            guard let split = line.firstIndex(of: ":") else { throw error }
            let key = String(line[..<split])
            let value = line[line.index(after: split)...].trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty, !value.isEmpty, info[key] == nil else { throw error }
            info[key] = value
        }
        return (info, parts[1].trimmingCharacters(in: .newlines).components(separatedBy: "\n"))
    }

    private static func identifier(_ text: String) -> Bool {
        guard let first = text.utf8.first, !(48...57).contains(first) else { return false }
        return text.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 95 }
    }

    private static func parts(_ value: String?, separatedBy separator: String = ",") -> [String] {
        guard let value else { return [] }
        return value.components(separatedBy: separator).map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static let baseKeys: Set<String> = [
        "schema", "id", "name", "hint", "status", "tags", "generator_seed",
        "expect_moves", "expect_optimal_routes", "expect_max_traps"
    ]
    private static let extraKeys: Set<String> = [
        "ridges", "currents", "blocks", "pressure_switches", "toggle_switches",
        "gates", "runes", "goal_requires", "whiteout"
    ]

    private static func parse(_ source: String, id: String, pack: Pack, requireCounts: Bool) throws -> Course {
        let error = Invalid.course(id)
        let (info, rows) = try document(source, error: error)
        let advanced = info["schema"] == "ice-level/2"
        guard info["schema"] == "ice-level/1" || (advanced && pack.usesPackV2),
              Set(info.keys).isSubset(of: advanced ? baseKeys.union(extraKeys) : baseKeys),
              info["status"] == "published",
              identifier(id), info["id"] == id,
              let name = info["name"], let hint = info["hint"],
              let par = Int(info["expect_moves"] ?? ""), par > 0,
              let whiteout = Bool(info["whiteout"] ?? "false"),
              let width = rows.first?.count, (3...10).contains(width), (3...10).contains(rows.count),
              rows.first == String(repeating: "#", count: width), rows.last == rows.first,
              rows.allSatisfy({ $0.count == width && $0.first == "#" && $0.last == "#" }) else { throw error }
        if let seed = info["generator_seed"], Int(seed) == nil { throw error }
        let tags = parts(info["tags"])
        guard !tags.contains("developer_preview"), tags.allSatisfy(identifier), Set(tags).count == tags.count else { throw error }

        var start: Square?, goal: Square?
        var walls: Set<Square> = [], crystals: Set<Square> = []
        var powder: Set<Square> = [], fragile: Set<Square> = [], ice: Set<Square> = []
        for (y, row) in rows.enumerated() {
            for (x, cell) in row.enumerated() {
                let p = Square(x: x, y: y)
                switch cell {
                case "#": walls.insert(p)
                case "O": crystals.insert(p)
                case "S" where start == nil: start = p
                case "G" where goal == nil: goal = p
                case "P" where pack.usesPackV2: powder.insert(p)
                case "F" where advanced: fragile.insert(p)
                case ".": ice.insert(p)
                default: throw error
                }
            }
        }
        guard let start, let goal else { throw error }
        let passable = ice.union(powder).union(fragile).union([start, goal])

        func coordinates(_ fields: [String]) throws -> Square {
            guard fields.count == 2, let x = Int(fields[0]), let y = Int(fields[1]) else { throw error }
            let p = Square(x: x, y: y)
            guard passable.contains(p) else { throw error }
            return p
        }
        func directed(_ record: String) throws -> (Square, Direction) {
            var fields = parts(record)
            guard fields.count == 3, let code = fields.popLast(),
                  let d = Direction.allCases.first(where: { $0.rawValue.uppercased().prefix(1) == code })
            else { throw error }
            return (try coordinates(fields), d)
        }

        // Ridges occupy directed edges. All other overlays must have a
        // distinct, unoccupied plain ice tile under them.
        var ridges: [Square: Set<Direction>] = [:]
        for record in parts(info["ridges"], separatedBy: ";") {
            let (p, d) = try directed(record)
            guard passable.contains(p.next(d)), ridges[p, default: []].insert(d).inserted else { throw error }
        }
        var currents: [Square: Direction] = [:]
        for record in parts(info["currents"], separatedBy: ";") {
            let (p, d) = try directed(record)
            guard ice.remove(p) != nil else { throw error }
            currents[p] = d
        }
        var blocks = Set<Square>()
        for record in parts(info["blocks"], separatedBy: ";") {
            let p = try coordinates(parts(record))
            guard ice.remove(p) != nil else { throw error }
            blocks.insert(p)
        }
        func grouped(_ key: String) throws -> [Square: String] {
            var result: [Square: String] = [:]
            for record in parts(info[key], separatedBy: ";") {
                let fields = parts(record, separatedBy: "@")
                guard fields.count == 2, identifier(fields[0]) else { throw error }
                let p = try coordinates(parts(fields[1]))
                guard ice.remove(p) != nil else { throw error }
                result[p] = fields[0]
            }
            return result
        }
        let pressure = try grouped("pressure_switches")
        let toggles = try grouped("toggle_switches")
        let gates = try grouped("gates")
        let runes = try grouped("runes")
        let requires = parts(info["goal_requires"])
        guard Set(pressure.values).union(toggles.values) == Set(gates.values),
              Set(requires).count == requires.count, Set(requires).isSubset(of: runes.values)
        else { throw error }

        let course = Course(id: id, name: name, hint: hint, par: par, width: width, height: rows.count,
                            start: start, goal: goal, walls: walls, crystals: crystals,
                            chapter: pack.name, chapterID: pack.id, whiteout: whiteout,
                            powder: powder, fragile: fragile, ridges: ridges, currents: currents, blocks: blocks,
                            pressureSwitches: pressure, toggleSwitches: toggles, gates: gates, runes: runes,
                            goalRequires: Set(requires))
        guard !course.hasCurrentLoop, course.solution(from: course.initial)?.count == par else { throw error }
        if requireCounts || info["expect_optimal_routes"] != nil {
            guard let count = Int(info["expect_optimal_routes"] ?? ""), count == course.optimalRoutes else { throw error }
        }
        if requireCounts || info["expect_max_traps"] != nil {
            guard let max = Int(info["expect_max_traps"] ?? ""), course.traps <= max else { throw error }
        }
        return course
    }
}
