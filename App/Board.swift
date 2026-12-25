import SwiftUI

// The Foundation boards all have a one-tile wall around their perimeter.
// The raised frame draws that wall, leaving more room for the playable cells.
private struct LayoutGrid {
    let columns: Int
    let rows: Int
    let tile: CGFloat
    var width: CGFloat { CGFloat(columns) * tile }
    var height: CGFloat { CGFloat(rows) * tile }

    init(_ level: Course, space: CGSize) {
        columns = level.width - 2
        rows = level.height - 2
        tile = floor(min((space.width - 26) / CGFloat(columns), (space.height - 26) / CGFloat(rows)))
    }

    func center(_ point: Square) -> CGPoint {
        CGPoint(x: (CGFloat(point.x) - 0.5) * tile, y: (CGFloat(point.y) - 0.5) * tile)
    }
}

struct Board: View {
    @Environment(Session.self) private var game
    @GestureState private var drag: CGSize?
    @State private var pulse = false

    private func direction(_ size: CGSize) -> Direction? {
        Direction.swipe(dx: size.width, dy: size.height, threshold: game.progress.options.sensitivity.distance)
    }

    private var preview: Direction? {
        guard game.controlsEnabled else { return nil }
        if let drag { return direction(drag) }
        return game.suggestion ?? game.blocked
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .local)
            .updating($drag) { value, state, _ in state = value.translation }
            .onEnded { value in
                if let direction = direction(value.translation) { game.move(direction) }
            }
    }

    var body: some View {
        GeometryReader { proxy in
            let grid = LayoutGrid(game.course, space: proxy.size)
            ZStack(alignment: .topLeading) {
                ice(grid)
                goal(grid)
                if let preview { route(grid, preview) }
                Art("player-token-v1")
                    .frame(width: grid.tile * 0.97, height: grid.tile * 0.97)
                    .shadow(color: .polar.opacity(0.62), radius: 2, y: grid.tile * 0.043)
                    .position(grid.center(game.run.position))
                    .animation(game.duration > 0 ? .timingCurve(0.22, 0.54, 0.45, 1, duration: game.duration) : nil,
                               value: game.run.position)
                if let preview, game.run.destination(preview) == game.run.position {
                    let p = grid.center(game.run.position)
                    let d = grid.center(game.run.position.next(preview))
                    Image(systemName: "xmark.circle.fill")
                        .symbolRenderingMode(.palette).foregroundStyle(.white, .pink)
                        .font(.system(size: min(30, grid.tile * 0.47), weight: .heavy))
                        .position(x: p.x + 0.37 * (d.x - p.x), y: p.y + 0.37 * (d.y - p.y))
                }
            }
            .frame(width: grid.width, height: grid.height)
            .padding(11)
            .background {
                RoundedRectangle(cornerRadius: 21)
                    .fill(.linearGradient(colors: [Color(red: 0.16, green: 0.45, blue: 0.67), .polar,
                                                   Color(red: 0.04, green: 0.22, blue: 0.42)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay {
                        RoundedRectangle(cornerRadius: 21)
                            .strokeBorder(.linearGradient(colors: [.frost, .cyan.opacity(0.3), .lagoon.opacity(0.8)],
                                                          startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2)
                    }
                    .shadow(color: .black.opacity(0.55), radius: 9, y: 8)
            }
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .contentShape(Rectangle())
        .gesture(swipe)
        .allowsHitTesting(game.controlsEnabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ice board")
        .accessibilityValue(description)
        .accessibilityHint("Swipe to glide or use a direction action.")
        .accessibilityIdentifier("board")
        .accessibilityAction(named: "Glide up") { game.move(.up) }
        .accessibilityAction(named: "Glide right") { game.move(.right) }
        .accessibilityAction(named: "Glide down") { game.move(.down) }
        .accessibilityAction(named: "Glide left") { game.move(.left) }
        .onAppear { pulse = true }
    }

    private var description: String {
        let run = game.run
        let routes = Direction.allCases.compactMap { d -> String? in
            let end = run.destination(d)
            if end == run.position { return nil }
            return "\(d.rawValue) \(run.position.distance(to: end))" + (end == game.course.goal ? " to beacon" : "")
        }
        return "Column \(run.position.x), row \(run.position.y). Beacon column \(game.course.goal.x), row \(game.course.goal.y). " +
               routes.joined(separator: ", ")
    }

    private func ice(_ grid: LayoutGrid) -> some View {
        let course = game.course
        return ZStack(alignment: .topLeading) {
            Art.image("ice-surface-v2")
                .resizable().scaledToFill().frame(width: grid.width, height: grid.height).clipped()
            ForEach(0..<(grid.columns * grid.rows), id: \.self) { n in
                let p = Square(x: n % grid.columns + 1, y: n / grid.columns + 1)
                ZStack {
                    if course.walls.contains(p) {
                        Art("wall-surface-v1")
                    } else {
                        Rectangle().fill((p.x + p.y).isMultiple(of: 2) ? .white.opacity(0.18) : .white.opacity(0.02))
                        if course.crystals.contains(p) {
                            Art("blocker-stone-v1").padding(grid.tile * 0.017)
                                .shadow(color: .polar.opacity(0.42), radius: 1, y: grid.tile * 0.055)
                        } else if p == course.start && game.run.position != p {
                            Circle().strokeBorder(.blue.opacity(0.25), lineWidth: 2).padding(grid.tile * 0.33)
                        }
                    }
                }
                .frame(width: grid.tile, height: grid.tile)
                .overlay(Rectangle().strokeBorder(Color.polar.opacity(0.39), lineWidth: 0.75))
                .position(grid.center(p))
            }
        }
        .frame(width: grid.width, height: grid.height)
        .clipShape(.rect(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Color.polar.opacity(0.85), lineWidth: 2))
    }

    private func goal(_ grid: LayoutGrid) -> some View {
        ZStack {
            Circle().fill(Color.mintIce.opacity(0.5)).padding(grid.tile * 0.08)
            Circle().strokeBorder(Color(red: 0.0, green: 0.53, blue: 0.45), lineWidth: 2)
                .scaleEffect(pulse && !game.reduced ? 0.98 : 0.74)
                .opacity(pulse && !game.reduced ? 0.23 : 0.8)
                .animation(game.reduced ? nil : .easeInOut(duration: 1.3).repeatForever(autoreverses: true), value: pulse)
            Art("goal-beacon-v1").padding(grid.tile * 0.03)
                .shadow(color: .green.opacity(0.55), radius: 3, y: 2)
        }
        .frame(width: grid.tile, height: grid.tile)
        .position(grid.center(game.course.goal))
    }

    @ViewBuilder private func route(_ grid: LayoutGrid, _ direction: Direction) -> some View {
        let dest = game.run.destination(direction)
        if dest != game.run.position {
            let target = grid.center(dest)
            let line = Path { path in
                path.move(to: grid.center(game.run.position))
                path.addLine(to: target)
            }
            line.stroke(Color.polar.opacity(0.68), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            line.stroke(Color.mintIce, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [4, 7]))
            Image(systemName: "arrow.\(direction.rawValue).circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.mintIce, Color.polar)
                .font(.system(size: min(35, grid.tile * 0.61), weight: .heavy))
                .position(target)
        }
    }
}
