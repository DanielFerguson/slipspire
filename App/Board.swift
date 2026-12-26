import SwiftUI

// Courses include a solid perimeter. The raised bezel replaces those outer tiles.
struct Rink {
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

extension CGPoint {
    func box(_ side: CGFloat) -> CGRect {
        CGRect(x: x - side / 2, y: y - side / 2, width: side, height: side)
    }

    func towards(_ p: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: x + (p.x - x) * t, y: y + (p.y - y) * t)
    }
}

extension Direction {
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
    @State private var blink = false
    @State private var reentry: Date?
    @State private var fogStart: Date?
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
        .task(id: reduced || game.gliding || game.run.won || game.sheet != nil) {
            blink = false
            guard !reduced, !game.gliding, !game.run.won, game.sheet == nil else { return }
            // Just two redraws per blink. No display link on a resting board.
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(3.6))
                    blink = true
                    try await Task.sleep(for: .milliseconds(115))
                    blink = false
                } catch { return }
            }
        }
        .onChange(of: game.attemptID) {
            if !reduced { reentry = Date() }
        }
        .task(id: reentry) {
            guard reentry != nil else { return }
            try? await Task.sleep(for: .milliseconds(290))
            if !Task.isCancelled { reentry = nil }
        }
        .task(id: game.bumpID) {
            impact = nil
            guard game.blocked != nil, !reduced else { return }
            impact = Date()
            try? await Task.sleep(for: .milliseconds(240))
            if !Task.isCancelled { impact = nil }
        }
        .task(id: game.whiteoutActive ? game.attemptID : nil) {
            fogStart = nil
            guard game.whiteoutActive else { fogAttempt = nil; return }
            fogAttempt = game.attemptID
            visited = game.run.visited
            fogged = game.run.count > 0
            guard !fogged else { return }
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            fogged = true
            if !reduced {
                fogStart = Date()
                try? await Task.sleep(for: .milliseconds(550))
                if !Task.isCancelled { fogStart = nil }
            }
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
        let snow = reduced ? nil : fogStart
        let reappear = reduced || flight != nil ? nil : reentry
        let scene = RinkScene(course: game.course, grid: grid, state: game.run.state,
                              flight: flight, bump: bump, preview: preview,
                              memory: hidden ? (fogAttempt == game.attemptID ? visited : game.run.visited) : nil,
                              fogStart: snow, reentry: reappear, blink: blink && !reduced, reduced: reduced)
        let moving = flight != nil || bump != nil || snow != nil || reappear != nil
        TimelineView(.animation(paused: !moving)) { tick in
            Canvas { context, _ in scene.draw(in: context, at: tick.date) }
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
struct IceSurface: View, Equatable {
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

extension GraphicsContext {
    @MainActor func sprite(_ name: String, at p: CGPoint, size: CGFloat) {
        draw(Art.image(name), in: p.box(size))
    }

    func shadow(at p: CGPoint, tile: CGFloat) {
        let base = CGRect(x: p.x - tile * 0.32, y: p.y + tile * 0.19, width: tile * 0.64, height: tile * 0.20)
        fill(Path(ellipseIn: base), with: .color(Color.polar.opacity(0.22)))
    }
}
