import SwiftUI
import UIKit

@main
struct Review {
    // Inspect rendered pixels as well as the files. A valid PNG with no player,
    // beacon, ice or results stars should fail the review.
    private static func inspect(_ image: CGImage, name: String, board: Bool, result: Bool) {
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: 4 * w * h)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                    bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        var ice = 0, pink = 0, green = 0, gold = 0, white = 0
        for i in stride(from: 0, to: bytes.count, by: 12) {
            let (r, g, b) = (bytes[i], bytes[i+1], bytes[i+2])
            if r > 240 && g > 240 && b > 240 { white += 1 }
            if r > 220 && g > 157 && g < 238 && b < 130 { gold += 1 }
            if r > 160 && g < 102 && b < 165 { pink += 1 }
            if r < 115 && g > 180 && g > b { green += 1 }
            if r > 137 && g > 199 && b > 230 { ice += 1 }
        }
        precondition(white > 120, "\(name): content missing")
        if board {
            precondition(ice > w * h / 250, "\(name): no ice")
            precondition(pink >= 2, "\(name): no scarf")
            precondition(green > 4, "\(name): no beacon")
        }
        if result { precondition(gold > 480, "\(name): no gold stars") }
    }

    @MainActor static func settled(_ session: Session) async throws {
        let deadline = ContinuousClock.now + .seconds(3)
        while session.gliding {
            precondition(ContinuousClock.now < deadline, "Input lock never released on \(session.course.id)")
            try await Task.sleep(for: .milliseconds(1))
        }
    }

    @MainActor static func main() async throws {
        let root = Bundle.main.bundleURL
        let courses = try Campaign.read(root.appendingPathComponent("Courses"))
        try MotionChecks.run(courses, output: root)
        try await PlaytestChecks.run(courses)
        try await SwipeChecks.run(courses)
        let session = Session(courses: courses, store: nil)
        session.progress.options.sound = false
        session.progress.options.haptics = false
        session.progress.options.reducedMotion = true
        for url in try FileManager.default.contentsOfDirectory(at: root.appendingPathComponent("Artwork"), includingPropertiesForKeys: nil) {
            precondition(UIImage(named: "Artwork/" + url.lastPathComponent) != nil, url.lastPathComponent)
        }
        func snapshot(_ name: String, _ width: CGFloat = 414, _ height: CGFloat = 818,
                      type: DynamicTypeSize = .large, verifyBoard: Bool = false) throws {
            let content = RootView().environment(session).environment(\.colorScheme, .dark)
                .environment(\.dynamicTypeSize, type)
                .frame(width: width, height: height)
            let renderer = ImageRenderer(content: content)
            renderer.scale = 2
            renderer.proposedSize = ProposedViewSize(width: width, height: height)
            guard let image = renderer.uiImage, let png = image.pngData(), let cgImage = image.cgImage else {
                fatalError("No render")
            }
            try png.write(to: root.appendingPathComponent(name + ".png"))
            precondition(cgImage.width == Int(width * 2) && cgImage.height == Int(height * 2))
            inspect(cgImage, name: name, board: verifyBoard, result: session.page == .game && session.resultVisible)
            print("Rendered", name)
        }
        let check = Session(courses: courses, store: nil)
        check.progress.options.sound = false
        check.progress.options.haptics = false
        check.play(11)
        precondition(check.page == .home)
        check.play(0)
        check.move(.left)
        precondition(check.blocked == .left && check.run.count == 0)
        check.move(.down)
        check.move(.up)
        precondition(check.gliding && check.run.count == 1)
        try await settled(check)
        check.page = .home
        check.play(check.nextIndex)
        precondition(check.run.count == 1)
        check.undo()
        check.move(.right)
        check.restart()
        precondition(check.gliding && check.run.count == 0 && !check.run.clean && !check.run.won)
        try await settled(check)
        check.move(.right)
        try await settled(check)
        precondition(check.resultVisible && check.stars == 2)
        check.play(1)
        check.move(.up)
        try await settled(check)
        let bookmark = check.run.bookmark
        check.play(0)
        check.play(1)
        precondition(check.run.bookmark == bookmark)
        check.undo()
        try await settled(check)
        check.restart()
        precondition(check.run.clean && check.run.count == 0)
        check.hint()
        precondition(!check.run.assisted && check.suggestion == nil)
        check.hint()
        precondition(check.run.assisted && check.suggestion == .up)
        check.play(1)
        precondition(check.run.assisted && check.suggestion == nil)
        check.restart()
        precondition(!check.run.assisted)

        try snapshot("Home")
        try snapshot("Small", 375, 647)
        session.showCourses(at: 0)
        try snapshot("Courses")
        try snapshot("SmallCourses", 375, 647)
        session.showCourses(at: 12)
        try snapshot("PowderCourses")
        var moves = 0
        for i in courses.indices {
            let course = courses[i]
            // A debug build must still reject Whiteout before the first
            // campaign clear, even when explicitly requested.
            session.play(i, whiteout: course.whiteout)
            precondition(session.course.id == course.id && !session.whiteoutActive)
            if i == 0 { try snapshot("First", verifyBoard: true) }
            if i == 10 { try snapshot("Orbit", verifyBoard: true) }
            if i == 11 {
                try snapshot("Horizon", verifyBoard: true)
                session.progress.options.showArrows = true
                try snapshot("Arrows", 375, 647, verifyBoard: true)
                try snapshot("LargeText", 375, 647, type: .accessibility3, verifyBoard: true)
                session.progress.options.showArrows = false
            }
            if session.chapterEnd && course.whiteout {
                try snapshot(course.chapterID, verifyBoard: course.goalRequires.isEmpty)
            }
            let route = course.solution(from: session.run.state)!
            precondition(route.count == course.par)
            if i == 1 {
                session.hint()
                try snapshot("Clue")
                session.hint()
                try snapshot("Hint")
                session.restart()
            }
            for d in route {
                if course.id == "current_first_gust" && session.run.count == 2 {
                    session.hint()
                    session.hint()
                    try snapshot("Bend", verifyBoard: true)
                    session.play(i, resume: false)
                    for previous in route.prefix(2) {
                        session.move(previous)
                        try await settled(session)
                    }
                }
                session.move(d)
                try await settled(session)
                moves += 1
            }
            precondition(session.resultVisible && session.stars == 3 * (i + 1))
            if i == 0 {
                try snapshot("Clear")
                session.progress.options.reducedMotion = false
                try snapshot("ClearMotion")
                session.progress.options.reducedMotion = true
            }
            if i == 11 { try snapshot("Foundation") }
        }
        precondition(session.stars == 153 && session.allClear && moves == 343)
        precondition(session.progress.records.values.allSatisfy(\.unassisted))
        try snapshot("Complete")
        try snapshot("SmallComplete", 375, 647)
        session.showCourses(at: 50)
        try snapshot("Stars")
        session.play(50, resume: false, whiteout: true)
        precondition(session.whiteoutActive && !session.progress.options.whiteout)
        session.restart()
        precondition(session.whiteoutActive)
        session.progress.options.whiteout = true
        for i in courses.indices where courses[i].whiteout {
            session.play(i)
            precondition(session.whiteoutActive)
            for d in session.course.solution(from: session.run.state)! {
                session.move(d)
                try await settled(session)
            }
            precondition(session.progress.records[courses[i].id]?.whiteout == true)
        }
        session.play(0)
        session.move(.down)
        try await settled(session)
        session.undo()
        try await settled(session)
        try snapshot("Undo")
        session.move(.right)
        try await settled(session)
        precondition(!session.run.clean && session.stars == 153)
        try snapshot("Replay")
        print("PASS \(courses.count) courses, \(moves) glides, \(session.stars) stars and 7 Whiteout replays via Session")
    }
}
