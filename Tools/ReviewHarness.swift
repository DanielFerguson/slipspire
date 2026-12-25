import SwiftUI
import UIKit

@main
struct Review {
    @MainActor static func main() async throws {
        let root = Bundle.main.bundleURL
        let courses = try Campaign.read(root.appendingPathComponent("Courses"))
        let session = Session(courses: courses, store: nil)
        session.progress.options.sound = false
        session.progress.options.haptics = false
        session.progress.options.reducedMotion = true
        for url in try FileManager.default.contentsOfDirectory(at: root.appendingPathComponent("Artwork"), includingPropertiesForKeys: nil) {
            precondition(UIImage(named: "Artwork/" + url.lastPathComponent) != nil, url.lastPathComponent)
        }
        func snapshot(_ name: String, _ width: CGFloat = 414, _ height: CGFloat = 818) throws {
            let content = RootView().environment(session).environment(\.colorScheme, .dark)
                .frame(width: width, height: height)
            let renderer = ImageRenderer(content: content)
            renderer.scale = 2
            renderer.proposedSize = ProposedViewSize(width: width, height: height)
            guard let png = renderer.uiImage?.pngData() else { fatalError("no render") }
            try png.write(to: root.appendingPathComponent(name + ".png"))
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
        while check.gliding { try await Task.sleep(for: .milliseconds(5)) }
        check.page = .home
        check.play(check.nextIndex, resume: true)
        precondition(check.run.count == 1)
        check.undo()
        precondition(check.run.count == 0 && !check.run.clean)
        check.move(.right)
        while check.gliding { try await Task.sleep(for: .milliseconds(5)) }
        precondition(check.resultVisible && check.stars == 2)
        try snapshot("Home")
        try snapshot("Small", 375, 647)
        session.page = .courses
        try snapshot("Courses")
        try snapshot("SmallCourses", 375, 647)
        session.play(0)
        try snapshot("First")
        session.hint()
        try snapshot("Hint")
        session.move(.right)
        await Task.yield()
        try await Task.sleep(for: .milliseconds(50))
        precondition(session.resultVisible)
        try snapshot("Clear")
        for i in courses.indices.dropFirst() {
            session.play(i)
            if i == 10 { try snapshot("Orbit") }
            if i == 11 {
                try snapshot("Horizon")
                session.progress.options.showArrows = true
                try snapshot("Arrows", 375, 647)
            }
            for d in session.course.solution(from: session.run.position)! {
                session.move(d)
                while session.gliding { await Task.yield() }
            }
            precondition(session.resultVisible)
        }
        precondition(session.stars == 36 && session.allClear)
        try snapshot("Complete")
        session.page = .courses
        try snapshot("Stars")
        print("PASS all 12 courses, 36 stars via Session")
    }
}
