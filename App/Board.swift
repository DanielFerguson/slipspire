import SwiftUI

// Courses include a solid perimeter. The raised bezel replaces those outer tiles.
private struct Rink {
    let columns: Int
    let rows: Int
    let tile: CGFloat
    var size: CGSize { CGSize(width: CGFloat(columns) * tile, height: CGFloat(rows) * tile) }

    init(_ level: Course, space: CGSize) {
        columns = level.width - 2
        rows = level.height - 2
        tile = max(1, floor(min((space.width - 26) / CGFloat(columns), (space.height - 26) / CGFloat(rows))))
    }

    func center(_ p: Square) -> CGPoint {
        CGPoint(x: (CGFloat(p.x) - 0.5) * tile, y: (CGFloat(p.y) - 0.5) * tile)
    }

    func cell(_ p: Square) -> CGRect { center(p).box(tile) }
}

private extension CGPoint {
    func box(_ side: CGFloat) -> CGRect {
        CGRect(x: x - side / 2, y: y - side / 2, width: side, height: side)
    }

    func towards(_ p: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: x + (p.x - x) * t, y: y + (p.y - y) * t)
    }
}

private extension Direction {
    var opposite: Direction {
        switch self {
        case .up: .down
        case .right: .left
        case .down: .up
        case .left: .right
        }
    }

    var angle: Angle {
        switch self {
        case .up: .zero
        case .right: .degrees(90)
        case .down: .degrees(180)
        case .left: .degrees(-90)
        }
    }
}

struct Board: View {
    @Environment(Session.self) private var game
    @Environment(\.accessibilityReduceMotion) private var systemReduced
    @GestureState private var drag: Swipe?
    @State private var impact: Date?
    @State private var fogged = false
    @State private var visited: Set<Square> = []
    @State private var fogAttempt: UUID?

    private var reduced: Bool { systemReduced || game.reduced }

    private var hidden: Bool {
        game.whiteoutActive && (fogAttempt == game.attemptID ? fogged : game.run.count > 0)
    }

    private func sample(_ value: CGSize, since last: Swipe?) -> Swipe {
        var swipe = last ?? Swipe(attempt: game.attemptID, count: game.run.count)
        swipe.update(dx: value.width, dy: value.height, sensitivity: game.progress.options.sensitivity)
        return swipe
    }

    private var preview: Direction? {
        guard game.controlsEnabled else { return nil }
        if let drag {
            return drag.selected(in: game.attemptID, count: game.run.count)
        }
        return game.suggestion ?? game.blocked
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .local)
            .updating($drag) { value, state, _ in
                let next = sample(value.translation, since: state)
                if state != next { state = next }
            }
            .onEnded { value in
                let final = sample(value.translation, since: drag)
                if let d = final.selected(in: game.attemptID, count: game.run.count) { game.move(d) }
            }
    }

    var body: some View {
        GeometryReader { proxy in
            let grid = Rink(game.course, space: proxy.size)
            ZStack {
                IceSurface(course: game.course, grid: grid).equatable()
                pieces(grid)
            }
            .frame(width: grid.size.width, height: grid.size.height)
            .clipShape(.rect(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.polar.opacity(0.75), lineWidth: 1.5))
            .padding(10)
            .background { bezel }
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .contentShape(Rectangle())
        .gesture(swipe)
        .allowsHitTesting(game.controlsEnabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ice board")
        .accessibilityValue(description)
        .accessibilityHint("Use a glide action or choose a direction button.")
        .accessibilityIdentifier("board")
        .accessibilityAction(named: "Glide up") { game.move(.up) }
        .accessibilityAction(named: "Glide right") { game.move(.right) }
        .accessibilityAction(named: "Glide down") { game.move(.down) }
        .accessibilityAction(named: "Glide left") { game.move(.left) }
        .task(id: game.bumpID) {
            impact = nil
            guard game.blocked != nil, !reduced else { return }
            impact = Date()
            try? await Task.sleep(for: .milliseconds(190))
            if !Task.isCancelled { impact = nil }
        }
        .task(id: game.whiteoutActive ? game.attemptID : nil) {
            guard game.whiteoutActive else { fogAttempt = nil; return }
            fogAttempt = game.attemptID
            visited = game.run.visited
            fogged = game.run.count > 0
            guard !fogged else { return }
            try? await Task.sleep(for: .milliseconds(1500))
            if !Task.isCancelled { fogged = true }
        }
        .onChange(of: game.gliding ? -1 : game.run.count) { _, count in
            // Reveal each new cell as the token passes it, never ahead of time.
            if game.whiteoutActive && count >= 0 { visited = game.run.visited }
        }
    }

    private var bezel: some View {
        let shape = RoundedRectangle(cornerRadius: 20)
        return shape
            .fill(.linearGradient(colors: [Color(red: 0.17, green: 0.48, blue: 0.74), .polar,
                                           Color(red: 0.05, green: 0.27, blue: 0.52)],
                                  startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                shape.strokeBorder(.linearGradient(colors: [.white, .cyan.opacity(0.55), .frost, .lagoon],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2)
                shape.inset(by: 7).stroke(Color.frost.opacity(0.48), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.5), radius: 10, y: 8)
    }

    @ViewBuilder private func pieces(_ grid: Rink) -> some View {
        let flight = reduced ? nil : game.flight
        let bump = reduced || game.blocked == nil ? nil : impact
        let scene = RinkScene(course: game.course, grid: grid, state: game.run.state,
                              flight: flight, bump: bump, preview: preview,
                              memory: hidden ? (fogAttempt == game.attemptID ? visited : game.run.visited) : nil)
        if flight != nil || bump != nil {
            TimelineView(.animation) { tick in
                Canvas { context, _ in scene.draw(in: context, at: tick.date) }
            }
        } else {
            Canvas { context, _ in scene.draw(in: context, at: .distantPast) }
        }
    }

    private var description: String {
        let current = game.run.state
        let level = game.course
        let p = current.position
        var text = "Column \(p.x), row \(p.y)."
        if !hidden || p.distance(to: level.goal) <= 1 {
            text += " \(level.goalActive(current) ? "Beacon" : "Sealed beacon") column \(level.goal.x), row \(level.goal.y)."
        }
        let routes = Direction.allCases.compactMap { d -> String? in
            let slide = level.slide(from: current, toward: d)
            guard slide.moved else { return nil }
            if hidden { return d.rawValue }
            let end = slide.state.position
            var action = "\(d.rawValue) to \(end.x), \(end.y)"
            if slide.failure == .fragile { action += ", breaks ice and restarts" }
            else if slide.failure == .loop { action += ", trapped in a current and restarts" }
            else if slide.state.won { action += ", beacon" }
            else if let b = slide.blockPath.last { action += ", push to \(b.x), \(b.y)" }
            else if slide.state.collected != current.collected { action += ", collect rune" }
            else if slide.state.toggled != current.toggled { action += ", toggle gate" }
            else if slide.state.pressure != nil { action += ", hold gate" }
            else if slide.state.cracked != current.cracked { action += ", cracks ice" }
            return action
        }
        return text + " " + routes.joined(separator: ". ")
    }
}

// Dragging, sliding, and bumping only invalidate the foreground.
private struct IceSurface: View, Equatable {
    let course: Course
    let grid: Rink

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.course.id == rhs.course.id && lhs.grid.size == rhs.grid.size
    }

    var body: some View {
        Canvas { context, size in
            let board = CGRect(origin: .zero, size: size)
            let ice = Art.image("ice-surface-v2")
            context.draw(ice, in: board)
            context.fill(Path(board), with: .linearGradient(Gradient(colors: [.white.opacity(0.18), .clear, .blue.opacity(0.18)]),
                                                                 startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
            for row in 1...grid.rows {
                for column in 1...grid.columns {
                    let cell = Square(x: column, y: row)
                    let rect = grid.cell(cell)
                    if course.walls.contains(cell) {
                        context.draw(Art.image("wall-surface-v1"), in: rect)
                    } else if course.powder.contains(cell) {
                        context.draw(Art.image("powder-surface-v1"), in: rect)
                        let flake = Text(Image(systemName: "snowflake"))
                            .font(.system(size: grid.tile * 0.42, weight: .semibold))
                            .foregroundColor(Color(red: 0.20, green: 0.43, blue: 0.67))
                        context.draw(flake, at: grid.center(cell))
                    } else if (row + column).isMultiple(of: 2) {
                        context.fill(Path(rect), with: .color(.white.opacity(0.15)))
                    }
                    let tile = Path(roundedRect: rect.insetBy(dx: 1.3, dy: 1.3), cornerRadius: 2)
                    context.stroke(tile, with: .color(.white.opacity(0.46)), lineWidth: 0.85)
                }
            }
            var seams = Path()
            for col in 1..<grid.columns {
                let x = CGFloat(col) * grid.tile + 0.5
                seams.move(to: CGPoint(x: x, y: 0))
                seams.addLine(to: CGPoint(x: x, y: size.height))
            }
            for row in 1..<grid.rows {
                let y = CGFloat(row) * grid.tile + 0.5
                seams.move(to: CGPoint(x: 0, y: y))
                seams.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(seams, with: .color(Color.polar.opacity(0.28)), lineWidth: 1)
            for (cell, group) in Array(course.pressureSwitches) + Array(course.toggleSwitches) {
                for (gate, linked) in course.gates where group == linked {
                    var cable = Path()
                    cable.move(to: grid.center(cell))
                    cable.addLine(to: grid.center(gate))
                    let tint = course.pressureSwitches[cell] == nil ? Color.indigo : Color.teal
                    context.stroke(cable, with: .color(tint.opacity(0.7)),
                                   style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 5]))
                }
            }
            for cell in course.crystals {
                let base = grid.center(cell)
                context.shadow(at: base, tile: grid.tile)
                context.sprite("blocker-stone-v1", at: base, size: grid.tile)
            }
            for (cell, direction) in course.currents {
                var c = context
                c.translateBy(x: grid.center(cell).x, y: grid.center(cell).y)
                c.rotate(by: direction.angle)
                c.addFilter(.shadow(color: Color.polar.opacity(0.68), radius: 0.65, y: 1))
                c.sprite("current-v1", at: .zero, size: grid.tile * 0.9)
            }
            // A chevron points across the lip in the permitted direction.
            for (cell, faces) in course.ridges {
                for d in faces {
                    let neighbor = cell.next(d)
                    let twoSided = course.ridges[neighbor]?.contains(d.opposite) == true
                    let edge = grid.center(cell).towards(grid.center(neighbor), 0.41)
                    var c = context
                    c.translateBy(x: edge.x, y: edge.y)
                    c.rotate(by: d.angle)
                    c.sprite("ridge-v1", at: .zero, size: grid.tile * 0.89)
                    let bar = CGRect(x: -grid.tile * 0.29, y: -1.5, width: grid.tile * 0.58, height: 3)
                    c.fill(Path(roundedRect: bar, cornerRadius: 1.5), with: .color(Color.polar))
                    if !twoSided {
                        let p = CGPoint(x: 0, y: -grid.tile * 0.065)
                        c.fill(Path(ellipseIn: p.box(grid.tile * 0.29)), with: .color(Color.polar))
                        c.draw(Text(Image(systemName: "chevron.down"))
                            .font(.system(size: grid.tile * 0.16, weight: .heavy))
                            .foregroundColor(.white), at: p)
                    }
                }
            }
        }
    }
}

private extension GraphicsContext {
    @MainActor func sprite(_ name: String, at p: CGPoint, size: CGFloat) {
        draw(Art.image(name), in: p.box(size))
    }

    func shadow(at p: CGPoint, tile: CGFloat) {
        let base = CGRect(x: p.x - tile * 0.32, y: p.y + tile * 0.19, width: tile * 0.64, height: tile * 0.20)
        fill(Path(ellipseIn: base), with: .color(Color.polar.opacity(0.22)))
    }
}

// The same path is traversed in reverse for undo. A block starts sliding on
// contact, then continues while the player rests in its original square.
private struct Motion {
    let route: [Square]
    let player: CGFloat
    let crate: CGFloat
    let finish: CGFloat
    let undo: Bool

    init(_ flight: Flight, date: Date) {
        let slide = flight.slide
        route = [flight.origin.position] + slide.path
        undo = flight.isUndo
        let phase = min(1, max(0, date.timeIntervalSince(flight.start) / max(0.001, flight.duration)))
        let travel = slide.failed ? 0.64 : 0.82
        let t = min(1, phase / travel)
        // A short acceleration and coast, followed by a sharper braking phase.
        let distance = t + 0.52 * t * (1 - t) * (2 * t - 1)
        let playerSteps = CGFloat(slide.path.count)
        let totalSteps = playerSteps + CGFloat(max(0, slide.blockPath.count - 1))
        let step = totalSteps * (undo ? 1 - distance : distance)
        player = min(playerSteps, step)
        crate = max(0, step - playerSteps + 1)
        finish = min(1, max(0, (phase - travel) / (1 - travel)))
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
private struct RinkScene {
    let course: Course
    let grid: Rink
    let state: PuzzleState
    let flight: Flight?
    let bump: Date?
    let preview: Direction?
    let memory: Set<Square>?
    private var tile: CGFloat { grid.tile }

    func draw(in context: GraphicsContext, at date: Date) {
        let motion = flight.map { Motion($0, date: date) }
        let current: PuzzleState
        if let motion, let flight {
            current = motion.visibleState(flight, course: course)
        } else {
            current = state
        }
        var point = grid.center(current.position)
        let fall = flight?.slide.failed == true
        let finish = motion?.finish ?? 0
        var lean: CGFloat = 0
        var squeeze: CGFloat = 0
        if let motion {
            point = motion.center(grid, motion.route, motion.player)
            let behind = motion.center(grid, motion.route, motion.player + (motion.undo ? 0.5 : -0.5))
            lean = (point.x - behind.x) / tile * 28 * (1 - finish)
            squeeze = 0.09 * sin(.pi * finish)
        }
        if let bump, let preview {
            let t = min(1, max(0, date.timeIntervalSince(bump) / 0.19))
            let press = sin(.pi * t) * (1 - t)
            point = point.towards(grid.center(current.position.next(preview)), 0.16 * press)
            squeeze = 0.16 * press
        }

        let breaking = flight?.slide.failure == .fragile && finish > 0
        mechanisms(context, current, breaking: breaking)
        let blocks = flight?.origin.blocks ?? state.blocks
        for cell in blocks where cell != flight?.slide.blockOrigin {
            crate(context, at: grid.center(cell))
        }
        if let motion, let slide = flight?.slide, let b = slide.blockOrigin {
            crate(context, at: motion.center(grid, [b] + slide.blockPath, motion.crate))
        }
        let predicted = preview.map { course.slide(from: state, toward: $0) }
        if let predicted, let preview, predicted.moved {
            guide(context, slide: predicted, heading: preview)
        }
        if let motion {
            trail(context, motion)
            if finish > 0 {
                burst(context, at: point, t: finish, fall: fall, won: current.won)
            }
        }
        if let memory {
            let cells = motion?.crossed ?? [current.position]
            mist(context, current: cells.last ?? current.position, seen: memory.union(cells))
        }

        let scale = fall ? 1 - 0.86 * finish : 1
        var token = context
        token.opacity = fall ? 1 - finish : 1
        token.shadow(at: point, tile: tile * scale)
        token.translateBy(x: point.x, y: point.y)
        token.rotate(by: .degrees(lean + (fall ? 75 * finish : 0)))
        token.scaleBy(x: scale * (1 + squeeze), y: scale * (1 - squeeze))
        token.addFilter(.shadow(color: Color.polar.opacity(0.4), radius: 1.6, y: 2))
        let face = current.won ? "victory-mascot-v1" : ((bump != nil || fall) ? "settings-mascot-v1" : "player-token-v1")
        token.sprite(face, at: .zero, size: tile)
        if let preview, predicted?.moved == false {
            let p = point.towards(grid.center(current.position.next(preview)), 0.34)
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

    private func crate(_ c: GraphicsContext, at point: CGPoint) {
        c.shadow(at: point, tile: tile)
        c.sprite("movable-block-v1", at: point, size: tile * 1.1)
    }

    private func mist(_ c: GraphicsContext, current: Square, seen: Set<Square>) {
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
                fog.opacity = remembered.contains(p) ? 0.55 : 1
                let rect = grid.cell(p)
                fog.clip(to: Path(rect))
                fog.draw(snow, in: grid.center(p).box(tile * 1.21))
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
        let fade = 1 - m.finish
        c.stroke(tail, with: .color(.cyan.opacity(0.5 * fade)),
                 style: StrokeStyle(lineWidth: tile * 0.19, lineCap: .round, lineJoin: .round))
        c.stroke(tail, with: .color(.white.opacity(0.94 * fade)),
                 style: StrokeStyle(lineWidth: tile * 0.08, lineCap: .round, lineJoin: .round))
    }

    private func burst(_ c: GraphicsContext, at p: CGPoint, t: CGFloat, fall: Bool, won: Bool) {
        let color: Color = fall ? .orange : (won ? .mintIce : .white)
        let radius = tile * (0.32 + (won ? 0.83 : 0.44) * t)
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
