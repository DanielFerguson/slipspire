import AVFAudio
import SwiftUI

/// Draw the actual foreground at fixed instants, independent of the host's
/// refresh rate. Look for the moving pieces and verify the location of effects.
@MainActor
enum MotionChecks {
    struct Pixels {
        let w: Int
        let h: Int
        let bytes: [UInt8]

        init(_ image: CGImage) {
            let width = image.width, height = image.height
            w = width
            h = height
            var data = [UInt8](repeating: 0, count: width * height * 4)
            data.withUnsafeMutableBytes { buf in
                let context = CGContext(data: buf.baseAddress, width: width, height: height,
                                        bitsPerComponent: 8, bytesPerRow: width * 4,
                                        space: CGColorSpaceCreateDeviceRGB(),
                                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            bytes = data
        }

        func count(_ rect: CGRect, matching test: (Int, Int, Int) -> Bool) -> Int {
            let area = rect.intersection(CGRect(x: 0, y: 0, width: w, height: h))
            precondition(!area.isNull)
            var n = 0
            for y in Int(area.minY)..<Int(area.maxY) {
                for x in Int(area.minX)..<Int(area.maxX) {
                    let i = 4 * (y * w + x)
                    if test(Int(bytes[i]), Int(bytes[i+1]), Int(bytes[i+2])) { n += 1 }
                }
            }
            return n
        }

        func scarf(_ rect: CGRect) -> Int { count(rect) { $0 > 157 && $1 < 98 && $2 < 162 } }
        func block(_ rect: CGRect) -> Int { count(rect) { $0 > $1 + 20 && $2 > $0 + 40 && $2 > 123 } }

        func difference(_ other: Pixels, in rect: CGRect) -> Int {
            precondition(w == other.w && h == other.h)
            let area = rect.intersection(CGRect(x: 0, y: 0, width: w, height: h))
            var delta = 0
            for y in Int(area.minY)..<Int(area.maxY) {
                for x in Int(area.minX)..<Int(area.maxX) {
                    let i = 4 * (y * w + x)
                    // On the cyan face a pupil shift is mostly green and blue.
                    if abs(Int(bytes[i]) - Int(other.bytes[i])) > 14 ||
                        abs(Int(bytes[i+1]) - Int(other.bytes[i+1])) > 14 ||
                        abs(Int(bytes[i+2]) - Int(other.bytes[i+2])) > 14 {
                        delta += 1
                    }
                }
            }
            return delta
        }
    }

    static func run(_ courses: [Course], output: URL) throws {
        for effect in Feedback.Cue.allCases {
            let audio = try AVAudioPlayer(data: Feedback.effect(effect))
            precondition(audio.duration > 0.035 && audio.duration < 0.55)
        }
        func scene(_ id: String, _ setup: [Direction], _ direction: Direction, undo: Bool = false) -> RinkScene {
            let course = courses.first { $0.id == id }!
            var attempt = Attempt(course)
            for d in setup { precondition(attempt.move(d)) }
            let slide = course.slide(from: attempt.state, toward: direction)
            precondition(slide.moved)
            let action = Flight(course: course, origin: attempt.state, slide: slide, undo: undo, reduced: false)
            let size = CGSize(width: (course.width - 2) * 92 + 26, height: (course.height - 2) * 92 + 26)
            return RinkScene(course: course, grid: Rink(course, space: size),
                             state: undo ? attempt.state : slide.state,
                             flight: action, bump: nil, preview: nil, memory: nil)
        }

        @discardableResult
        func render(_ scene: RinkScene, _ t: Double, _ label: String? = nil) throws -> Pixels {
            let date = (scene.fogStart ?? .distantPast).addingTimeInterval(t)
            let size = scene.grid.size
            let content = ZStack {
                IceSurface(course: scene.course, grid: scene.grid)
                Canvas { context, _ in scene.draw(in: context, at: date, flightTime: t) }
            }.frame(width: size.width, height: size.height)
            let renderer = ImageRenderer(content: content)
            renderer.scale = 1
            guard let image = renderer.uiImage, let cg = image.cgImage else { fatalError("Missing motion render") }
            if let label { try image.pngData()!.write(to: output.appendingPathComponent("Motion-" + label + ".png")) }
            return Pixels(cg)
        }

        // Holding a swipe may turn the skater. It must not mark the route,
        // reveal a dangerous landing or show the future location of a crate.
        func checkHold(_ scene: RinkScene, toward direction: Direction, reduced: Bool = false,
                       label: String? = nil) throws {
            let origin = scene.flight!.origin
            func pose(_ facing: Direction?) -> RinkScene {
                RinkScene(course: scene.course, grid: scene.grid, state: origin,
                          flight: nil, bump: nil, preview: facing, memory: nil, reduced: reduced)
            }
            let idle = try render(pose(nil), 0)
            let held = try render(pose(direction), 0, label)
            let cell = scene.grid.cell(origin.position)
            let field = CGRect(origin: .zero, size: scene.grid.size)
            let changed = held.difference(idle, in: cell)
            precondition(changed > 10, "Missing directional look on \(scene.course.id)")
            precondition(changed == held.difference(idle, in: field), "Route revealed on \(scene.course.id)")
            // The pink blocked badge could fit entirely within the skater's tile.
            precondition(held.scarf(cell) < idle.scarf(cell) + 40, "Premature blocked marker")
        }

        let crowns = scene("summit_two_crowns", [.right, .up, .left, .up, .down, .right,
            .down, .left, .down, .right, .down], .up)
        precondition(!crowns.flight!.cues.contains { $0.effect == .unlock })
        let opening = scene(courses[0].id, [], .right)
        let glide = opening.flight!
        let first = opening.grid.cell(glide.origin.position)
        let middle = opening.grid.cell(glide.slide.path[0])
        let last = opening.grid.cell(opening.course.goal)
        try checkHold(opening, toward: .right, label: "Look")
        try checkHold(opening, toward: .right, reduced: true)
        try checkHold(opening, toward: .up)
        let launch = try render(opening, 1.0 / 60, "Launch")
        let moving = try render(opening, glide.timing.time(atStep: 1), "Glide")
        let arrival = try render(opening, glide.timing.impactTime + 0.052, "Beacon")
        precondition(glide.timing.sample(at: 1.0 / 60).player > 0 && launch.scarf(first.union(middle)) > 16)
        precondition(moving.scarf(middle) > 16 && arrival.scarf(last) > 16)
        precondition(moving.scarf(first) < 4 && arrival.scarf(first) < 4)
        let hit = scene(courses[0].id, [], .down)
        let contact = hit.flight!.timing.impactTime
        let shimmer = try render(hit, contact + 0.054, "Crystal")
        let still = try render(hit, contact + 0.20)
        let crystal = hit.grid.cell(hit.flight!.contact!)
        precondition(shimmer.difference(still, in: crystal) > 60)
        let blocked = RinkScene(course: hit.course, grid: hit.grid, state: hit.state,
                                flight: nil, bump: .distantPast, preview: .down, memory: nil)
        let bump = try render(blocked, 0.054, "Bump")
        precondition(bump.difference(still, in: crystal) > 60, "Missing committed impact")
        let push = scene("shifting_first_push", [.down, .left], .up)
        try checkHold(push, toward: .up)
        let flight = push.flight!
        let stop = push.grid.cell(flight.slide.state.position)
        let end = push.grid.cell(flight.slide.blockPath.last!)
        let coast = try render(push, flight.timing.playerImpactTime + 0.03, "Coast")
        let impact = try render(push, flight.timing.impactTime + 0.04, "Block")
        let stable = try render(push, flight.timing.duration)
        precondition(coast.scarf(stop) > 15 && coast.block(end) < 80)
        precondition(impact.block(end) > 100 && impact.scarf(stop) > 15)
        precondition(impact.difference(stable, in: end) > 60 && impact.difference(stable, in: stop) < 8)
        let turn = scene("current_first_gust", [.down, .right], .up)
        try checkHold(turn, toward: .up, label: "HeldTurn")
        let gust = turn.flight!.crossings[0].time
        try render(turn, gust + 0.026, "Turn")
        let reverse = scene("current_first_gust", [.down, .right], .up, undo: true)
        let back = try render(reverse, reverse.flight!.timing.duration, "Undo")
        precondition(back.scarf(reverse.grid.cell(reverse.state.position)) > 16)
        let fall = scene("fracture_first_crack", [.up, .right], .left)
        try checkHold(fall, toward: .left)
        let crack = fall.flight!.timing.impactTime
        let fracture = try render(fall, crack + 0.11, "Fracture")
        let sink = try render(fall, crack + 0.335, "Fall")
        let hole = fall.grid.cell(fall.state.position)
        precondition(fracture.scarf(hole) > 12 && sink.scarf(hole) < 3)
        let powder = scene("powder_deep_powder", [], .right)
        let fog = RinkScene(course: powder.course, grid: powder.grid, state: powder.course.initial,
                            flight: nil, bump: nil, preview: nil, memory: [powder.course.start], fogStart: Date())
        let clear = try render(fog, 0)
        let front = try render(fog, 0.21, "Snow")
        let whiteout = try render(fog, 0.56, "Whiteout")
        let field = CGRect(origin: .zero, size: fog.grid.size)
        let partial = front.difference(clear, in: field)
        precondition(partial > 500 && whiteout.difference(clear, in: field) > 2 * partial)
        precondition(whiteout.difference(clear, in: fog.grid.cell(fog.state.position)) == 0)
        print("PASS motion frames and", Feedback.Cue.allCases.count, "decoded sound effects")
        benchmark([opening, turn, push, fall, fog])
    }

    // Compare builds on the same Mac. This times only the animated foreground,
    // without PNG encoding, layout of other screens, or hardware compositing.
    private static func benchmark(_ scenes: [RinkScene]) {
        var costs: [Double] = []
        for scene in scenes {
            let size = scene.grid.size
            let duration = scene.flight?.timing.duration ?? 0.55
            for frame in 0...24 {
                let t = duration * Double(frame) / 24
                let date = (scene.fogStart ?? .distantPast).addingTimeInterval(t)
                let ms: Double = autoreleasepool {
                    let start = ContinuousClock.now
                    let renderer = ImageRenderer(content: Canvas { context, _ in
                        scene.draw(in: context, at: date, flightTime: t)
                    }.frame(width: size.width, height: size.height))
                    renderer.scale = 2
                    precondition(renderer.cgImage != nil)
                    return (ContinuousClock.now - start) / .milliseconds(1)
                }
                if frame > 0 { costs.append(ms) }
            }
        }
        costs.sort()
        print(String(format: "Offscreen foreground (%d frames) median %.2f ms, p95 %.2f ms",
                     costs.count, costs[costs.count / 2], costs[costs.count * 95 / 100]))
    }
}
