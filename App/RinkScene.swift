import SwiftUI

// The same path is traversed in reverse for undo. A block starts sliding on
// contact, then continues while the player rests in its original square.
private struct Motion {
    let route: [Square]
    let player: CGFloat
    let crate: CGFloat
    let finish: CGFloat
    let playerFinish: CGFloat
    let anticipation: CGFloat
    let elapsed: Double
    let undo: Bool

    init(_ flight: Flight, time: Double?) {
        elapsed = time ?? (ContinuousClock.now - flight.start) / .seconds(1)
        let sample = flight.timing.sample(at: elapsed)
        route = flight.route
        undo = flight.isUndo
        player = sample.player
        crate = sample.crate
        finish = sample.finish
        playerFinish = sample.playerFinish
        anticipation = sample.anticipation
    }

    func center(_ grid: Rink, _ path: [Square], _ progress: CGFloat) -> CGPoint {
        let i = min(path.count - 1, max(0, Int(progress)))
        let start = grid.center(path[i])
        guard i + 1 < path.count else { return start }
        return start.towards(grid.center(path[i + 1]), max(0, progress - CGFloat(i)))
    }

    var crossed: [Square] {
        let i = max(0, min(route.count - 1, Int(player + 0.5)))
        return undo ? Array(route[i...].reversed()) : Array(route[...i])
    }

    // Switches and runes change as the token crosses each cell. A pressure
    // plate keeps the old gate open until the new landing, as in the model.
    func visibleState(_ flight: Flight, course: Course) -> PuzzleState {
        if player >= CGFloat(route.count - 1) { return flight.slide.state }
        var state = flight.origin
        for cell in route.dropFirst().prefix(Int(player + 0.3)) {
            if let group = course.toggleSwitches[cell] {
                if state.toggled.remove(group) == nil { state.toggled.insert(group) }
            }
            if let rune = course.runes[cell] { state.collected.insert(rune) }
        }
        return state
    }
}

@MainActor
struct RinkScene {
    let course: Course
    let grid: Rink
    let state: PuzzleState
    let flight: Flight?
    let bump: Date?
    let preview: Direction?
    let memory: Set<Square>?
    var fogStart: Date?
    var reentry: Date?
    var blink = false
    var reduced = false
    var tile: CGFloat { grid.tile }

    func draw(in context: GraphicsContext, at date: Date, flightTime: Double? = nil) {
        let motion = flight.map { Motion($0, time: flightTime) }
        let current: PuzzleState
        if let motion, let flight {
            current = motion.visibleState(flight, course: course)
        } else {
            current = state
        }
        let finish = motion?.finish ?? 0
        let fall = flight?.slide.failed == true
        let impact = bump.map { phase(date.timeIntervalSince($0) / 0.24) }
        let breaking = flight?.slide.failure == .fragile && finish > 0.24
        mechanisms(context, current, breaking: breaking)
        if let motion, let flight {
            reactions(context, flight: flight, elapsed: motion.elapsed)
            trail(context, motion)
        }
        let blocks = flight?.origin.blocks ?? state.blocks
        for cell in blocks where cell != flight?.slide.blockOrigin {
            crate(context, at: grid.center(cell))
        }
        var movingBlock: CGPoint?
        if let motion, let slide = flight?.slide, let b = slide.blockOrigin {
            let path = [b] + slide.blockPath
            let location = motion.center(grid, path, motion.crate)
            let before = motion.center(grid, path, motion.crate + (motion.undo ? 0.28 : -0.28))
            let weight = motion.undo ? 0 : rebound(finish)
            let p = location.towards(before, -0.21 * weight)
            movingBlock = motion.undo ? nil : p
            crate(context, at: p, compression: 0.09 * weight, sideways: abs(before.x - location.x) > 0)
        }
        let predicted = preview.map { course.slide(from: state, toward: $0) }
        if let predicted, let preview, predicted.moved {
            guide(context, slide: predicted, heading: preview)
        }

        let pose = pose(in: current, motion: motion, impact: impact)
        if let motion, finish > 0 {
            let hit = movingBlock ?? pose.point
            if !motion.undo {
                burst(context, at: hit, t: finish, fall: fall, won: current.won)
                if let p = flight?.contact, course.crystals.contains(p) {
                    shimmer(context, cell: p, from: hit, t: finish)
                }
                if course.powder.contains(current.position) {
                    flurry(context, at: hit, t: finish)
                }
            }
        } else if let impact, let preview {
            let target = current.position.next(preview)
            if course.crystals.contains(target) {
                shimmer(context, cell: target, from: pose.point, t: impact)
            }
        }
        if let memory {
            let cells = motion?.crossed ?? [current.position]
            let phase = fogStart.map { date.timeIntervalSince($0) / 0.55 } ?? 1
            mist(context, current: cells.last ?? current.position, seen: memory.union(cells), progress: phase)
        }
        drawToken(context, pose: pose, motion: motion, date: date, won: current.won, fall: fall)

        if let preview, predicted?.moved == false {
            let p = pose.point.towards(grid.center(current.position.next(preview)), 0.34)
            badge(context, center: p, symbol: "xmark", color: .white, base: .pink)
        }
    }

    private func mechanisms(_ c: GraphicsContext, _ s: PuzzleState, breaking: Bool) {
        let beacon = grid.center(course.goal)
        let active = course.goalActive(s)
        let glow = active ? Color.mintIce : Color.sun
        c.fill(Path(ellipseIn: beacon.box(tile * 0.97)), with: .color(glow.opacity(0.5)))
        c.stroke(Path(ellipseIn: beacon.box(tile * 0.9)), with: .color(Color.teal.opacity(0.85)), lineWidth: 1.4)
        c.sprite("goal-beacon-v1", at: beacon, size: tile * 0.98)
        if !active {
            c.sprite("goal-seal-v1", at: beacon, size: tile)
            badge(c, center: beacon, symbol: "lock.fill", color: .sun, base: .polar)
        }
        for p in course.fragile {
            let crack = s.cracked.contains(p)
            let phase = breaking && p == s.position ? "breaking" : (crack ? "cracked" : "fresh")
            c.sprite("fragile-\(phase)-v1", at: grid.center(p), size: tile * 1.08)
            if crack {
                let inset = grid.cell(p).insetBy(dx: tile * 0.065, dy: tile * 0.065)
                let edge = Path(roundedRect: inset, cornerRadius: tile * 0.19)
                c.fill(edge, with: .color(.orange.opacity(0.20)))
                c.stroke(edge, with: .color(.orange), style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
            }
        }
        for (p, group) in course.pressureSwitches {
            c.sprite(s.pressure == group ? "pressure-on-v1" : "pressure-off-v1", at: grid.center(p), size: tile)
        }
        for (p, group) in course.toggleSwitches {
            c.sprite(s.toggled.contains(group) ? "toggle-on-v1" : "toggle-off-v1", at: grid.center(p), size: tile)
        }
        for (p, group) in course.gates {
            c.sprite(s.gateOpen(group) ? "gate-open-v1" : "gate-closed-v1", at: grid.center(p), size: tile * 1.06)
        }
        for (p, rune) in course.runes {
            c.sprite(s.collected.contains(rune) ? "rune-collected-v1" : "rune-v1", at: grid.center(p), size: tile)
        }
    }

    private func crate(_ c: GraphicsContext, at point: CGPoint, compression: CGFloat = 0, sideways: Bool = false) {
        c.shadow(at: point, tile: tile)
        var block = c
        block.translateBy(x: point.x, y: point.y)
        let squash = sideways ? -compression : compression
        block.scaleBy(x: 1 + squash, y: 1 - squash)
        block.sprite("movable-block-v1", at: .zero, size: tile * 1.1)
    }

    private func mist(_ c: GraphicsContext, current: Square, seen: Set<Square>, progress: CGFloat) {
        let snow = Art.image("whiteout-v1")
        var remembered = seen
        for p in seen {
            for d in Direction.allCases { remembered.insert(p.next(d)) }
        }
        for y in 1...grid.rows {
            for x in 1...grid.columns {
                let p = Square(x: x, y: y)
                guard current.distance(to: p) > 1 else { continue }
                var fog = c
                let offset = (CGFloat(y - 1) / CGFloat(grid.rows) * 0.42 + CGFloat(x - 1) / CGFloat(grid.columns) * 0.18)
                let t = phase((progress - offset) / 0.48)
                fog.opacity = (remembered.contains(p) ? 0.55 : 1) * t * t * (3 - 2 * t)
                let rect = grid.cell(p)
                fog.clip(to: Path(rect))
                let drift = (1 - t) * tile * 0.10
                fog.draw(snow, in: grid.center(p).box(tile * 1.21).offsetBy(dx: -drift, dy: -drift))
            }
        }
    }

    private func badge(_ c: GraphicsContext, center: CGPoint, symbol: String, color: Color, base: Color) {
        let size = min(36, tile * 0.58)
        let disc = Path(ellipseIn: center.box(size))
        c.fill(disc, with: .color(base))
        c.stroke(disc, with: .color(.white), lineWidth: 1.3)
        c.draw(Text(Image(systemName: symbol)).font(.system(size: size * 0.53, weight: .black))
            .foregroundColor(color), at: center)
    }

    private func guide(_ c: GraphicsContext, slide: Slide, heading: Direction) {
        let tint = slide.failed ? Color.orange : .mintIce
        if let b = slide.blockOrigin, let end = slide.blockPath.last {
            track(c, [b] + slide.blockPath, tint: .white, base: .indigo)
            var ghost = c
            ghost.opacity = 0.68
            ghost.sprite("movable-block-v1", at: grid.center(end), size: tile)
        }
        let path = [state.position] + slide.path
        let bent = zip(path, slide.path).contains { $0.next(heading) != $1 }
        track(c, path, tint: tint, base: .polar)
        let destination = grid.center(slide.state.position)
        if slide.failed {
            badge(c, center: destination, symbol: "exclamationmark", color: .white, base: .red)
        } else if bent && state.position != slide.state.position {
            badge(c, center: destination, symbol: "circle.fill", color: tint, base: .polar)
        }
        if bent {
            let start = grid.center(state.position)
            let arrow = start.towards(grid.center(state.position.next(heading)), 0.67)
            badge(c, center: arrow, symbol: "arrow." + heading.rawValue, color: tint, base: .polar)
        } else if !slide.failed {
            badge(c, center: destination, symbol: "arrow." + heading.rawValue, color: tint, base: .polar)
        }
    }

    private func track(_ c: GraphicsContext, _ squares: [Square], tint: Color, base: Color) {
        guard let first = squares.first else { return }
        var line = Path()
        line.move(to: grid.center(first))
        for p in squares.dropFirst() { line.addLine(to: grid.center(p)) }
        c.stroke(line, with: .color(base.opacity(0.78)),
                 style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
        c.stroke(line, with: .color(tint),
                 style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round, dash: [4, 6]))
    }

    private func trail(_ c: GraphicsContext, _ m: Motion) {
        var tail = Path()
        let back: CGFloat = m.undo ? 1 : -1
        tail.move(to: m.center(grid, m.route, m.player))
        for i in 1...16 {
            let step = max(0, m.player + back * CGFloat(i) * 0.105)
            tail.addLine(to: m.center(grid, m.route, step))
        }
        let fade = 1 - m.playerFinish
        guard fade > 0 else { return }
        for i in 1...10 {
            let step = m.player + back * CGFloat(i) * 0.16
            guard step > 0 && step < CGFloat(m.route.count - 1) else { continue }
            let center = m.center(grid, m.route, step)
            let drift = tile * 0.023 * CGFloat(i)
            let spark = CGPoint(x: center.x + drift * cos(CGFloat(i) * 4.2),
                                y: center.y + drift * sin(CGFloat(i) * 4.2))
            c.fill(Path(ellipseIn: spark.box(tile * 0.064 * fade)), with: .color(.white.opacity(0.86)))
        }
        c.stroke(tail, with: .color(.cyan.opacity(0.5 * fade)),
                 style: StrokeStyle(lineWidth: tile * 0.19, lineCap: .round, lineJoin: .round))
        c.stroke(tail, with: .color(.white.opacity(0.94 * fade)),
                 style: StrokeStyle(lineWidth: tile * 0.08, lineCap: .round, lineJoin: .round))
    }

    private func burst(_ c: GraphicsContext, at p: CGPoint, t: CGFloat, fall: Bool, won: Bool) {
        let color: Color = fall ? .orange : (won ? .mintIce : .white)
        let radius = tile * (0.32 + (won ? 0.83 : 0.44) * t)
        if won {
            c.fill(Path(ellipseIn: p.box(radius * 2.2)), with: .radialGradient(
                Gradient(colors: [.white, .mintIce.opacity(0.74 * (1 - t)), .clear]),
                center: p, startRadius: 0, endRadius: radius * 1.1))
            c.stroke(Path(ellipseIn: p.box(tile * (0.82 + t * 0.5))),
                     with: .color(.white.opacity(1 - t)), lineWidth: tile * 0.042)
        }
        c.stroke(Path(ellipseIn: p.box(radius * 2)), with: .color(color.opacity(1 - t)),
                 lineWidth: (1 - t) * tile * 0.055)
        for i in 0..<11 {
            let a = CGFloat(i) * .pi * 2 / 11
            let r = radius * (i.isMultiple(of: 2) ? 1.14 : 1.34)
            let q = CGPoint(x: p.x + r * cos(a), y: p.y + r * sin(a))
            c.fill(Path(ellipseIn: q.box(tile * 0.079 * (1 - t))), with: .color(color))
        }
    }
}

// Keep all movement relative to a tile, so a six-column room has the same
// character as the introductory boards. No extra updates on static frames.
private extension RinkScene {
    struct Pose {
        var point: CGPoint
        var lean: CGFloat = 0
        var squash: CGFloat = 0
        var gaze = CGVector.zero
    }

    func pose(in current: PuzzleState, motion: Motion?, impact: CGFloat?) -> Pose {
        var pose = Pose(point: grid.center(current.position))
        if let m = motion {
            let sign: CGFloat = m.undo ? -1 : 1
            let after = m.center(grid, m.route, m.player + sign * 0.32)
            let before = m.center(grid, m.route, m.player - sign * 0.32)
            let dx = after.x - before.x, dy = after.y - before.y
            let span = max(0.01, hypot(dx, dy))
            let v = CGVector(dx: dx / span, dy: dy / span)
            let load = m.anticipation
            let hit = rebound(m.playerFinish)
            let distance = (m.undo ? CGFloat(m.route.count - 1) - m.player : m.player)
            let tilt = phase(distance * 3) * (1 - m.playerFinish)
            let center = m.center(grid, m.route, m.player)
            let shift = tile * (0.075 * hit - 0.052 * load)
            pose.point = CGPoint(x: center.x + shift * v.dx, y: center.y + shift * v.dy)
            pose.lean = v.dx * (19 * tilt - 9 * load - 12 * hit) + v.dy * 5 * tilt
            pose.squash = (abs(v.dy) - abs(v.dx)) * (0.155 * hit - 0.05 * tilt) + 0.075 * load
            pose.gaze = CGVector(dx: v.dx * (1 - m.playerFinish), dy: v.dy * (1 - m.playerFinish))
        } else if let preview, !reduced {
            let ahead = grid.center(current.position.next(preview))
            let dx = (ahead.x - pose.point.x) / tile
            let dy = (ahead.y - pose.point.y) / tile
            if let impact {
                let press = rebound(impact)
                pose.point = pose.point.towards(ahead, 0.14 * press)
                pose.lean = 12 * dx * press
                pose.squash = 0.17 * (abs(dy) - abs(dx)) * press
            } else if bump == nil {
                pose.lean = dx * 6
                pose.gaze = CGVector(dx: dx, dy: dy)
                pose.point = pose.point.towards(ahead, 0.034)
            }
        }
        return pose
    }

    func drawToken(_ c: GraphicsContext, pose: Pose, motion: Motion?, date: Date, won: Bool, fall: Bool) {
        let finish = motion?.finish ?? 0
        let drop = fall ? phase((finish - 0.24) / 0.76) : 0
        let returnPhase = reentry.map { phase(date.timeIntervalSince($0) / 0.29) } ?? 1
        let pop = rebound(returnPhase)
        let lift = won ? sin(.pi * finish) : 0
        let scale = (1 - 0.92 * drop) * (0.73 + 0.27 * phase(returnPhase * 3) + 0.085 * pop + 0.13 * lift)
        let raised = tile * (0.12 * lift + 0.10 * pop)
        var token = c
        token.opacity = (1 - drop) * phase(returnPhase * 4)
        token.shadow(at: pose.point, tile: tile * scale)
        token.translateBy(x: pose.point.x, y: pose.point.y - raised)
        token.rotate(by: .degrees(pose.lean + 82 * drop - 14 * lift - 8 * pop))
        token.scaleBy(x: scale * (1 + pose.squash), y: scale * (1 - pose.squash))
        let eyesClosed = (bump != nil || (blink && preview == nil && motion == nil) ||
                          (fall && finish > 0) || returnPhase < 0.28)
        if won {
            token.sprite("victory-mascot-v1", at: .zero, size: tile)
        } else {
            token.sprite("player-token-v1", at: .zero, size: tile)
            if eyesClosed || pose.gaze != .zero { eyes(token, closed: eyesClosed, facing: pose.gaze) }
        }
    }

    // Work in the token artwork's 512-unit coordinate space. Draw the eye
    // detail independently so the rim, highlights and scarf never jump.
    func eyes(_ c: GraphicsContext, closed: Bool, facing: CGVector) {
        var face = c
        face.scaleBy(x: tile / 512, y: tile / 512)
        for x: CGFloat in [-52, 37] {
            let p = CGPoint(x: x, y: -5)
            var skin = face
            skin.clip(to: Path(ellipseIn: p.box(42)))
            skin.sprite("player-token-v1", at: CGPoint(x: 0, y: 46), size: 512)
            if closed {
                var lid = Path()
                lid.move(to: CGPoint(x: x - 14, y: -5))
                lid.addQuadCurve(to: CGPoint(x: x + 14, y: -5), control: CGPoint(x: x, y: 9))
                face.stroke(lid, with: .color(.polar), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            } else {
                let shift = CGPoint(x: 11 * facing.dx, y: 8 * facing.dy)
                var pupil = face
                pupil.clip(to: Path(ellipseIn: p.box(40).offsetBy(dx: shift.x, dy: shift.y)))
                pupil.sprite("player-token-v1", at: shift, size: 512)
            }
        }
    }
}
