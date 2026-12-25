import XCTest

@MainActor
final class SlipspireUITests: XCTestCase {
    private lazy var app = XCUIApplication()

    private func launch(fresh: Bool = true) {
        continueAfterFailure = false
        app.launchArguments = [fresh ? "-freshUITest" : "-resumeUITest"]
        app.launch()
        ready(app.buttons["start"])
    }

    private func item(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id]
    }

    private func ready(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.exists || element.waitForExistence(timeout: 8), "Missing \(element)", file: file, line: line)
        if !element.isEnabled || !element.isHittable {
            let usable = NSPredicate(format: "isEnabled == YES AND isHittable == YES")
            wait(for: [XCTNSPredicateExpectation(predicate: usable, object: element)], timeout: 5)
        }
    }

    private func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[id]
        ready(button, file: file, line: line)
        button.tap()
    }

    private func checkBoard(moves: Int, clean: Bool = true, file: StaticString = #filePath, line: UInt = #line) {
        // Hint is enabled again only after the glide animation has finished.
        ready(app.buttons["hint"], file: file, line: line)
        ready(item("board"), file: file, line: line)
        XCTAssertEqual(item("moves").value as? String, String(moves), file: file, line: line)
        XCTAssertEqual(item("clean").value as? String, clean ? "Available" : "Missed", file: file, line: line)
    }

    private func drag(x: CGFloat, y: CGFloat) {
        let start = item("board").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = start.withOffset(CGVector(dx: x, dy: y))
        start.press(forDuration: 0.08, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
    }

    func testOnlyCommittedCardinalDragsSpendMoves() {
        launch()
        tap("start")
        checkBoard(moves: 0)
        item("board").tap()
        checkBoard(moves: 0)
        drag(x: 0, y: 10)
        checkBoard(moves: 0)
        // Both right and down are legal, so either diagonal misclassification fails.
        drag(x: 62, y: 62)
        checkBoard(moves: 0)
        drag(x: -80, y: 0)
        checkBoard(moves: 0)
        XCTAssertFalse(app.buttons["undo"].isEnabled)
        drag(x: 0, y: 80)
        checkBoard(moves: 1)
        tap("undo")
        checkBoard(moves: 0, clean: false)
        tap("restart")
        checkBoard(moves: 0)
        item("board").swipeRight()
        XCTAssertTrue(item("result").waitForExistence(timeout: 5))
        tap("replay")
        checkBoard(moves: 0)
    }

    func testCourseCardRecoversSavedPositionAfterPlayingAnotherCourseAndRelaunching() {
        launch()
        tap("start")
        checkBoard(moves: 0)
        item("board").swipeRight()
        XCTAssertTrue(item("result").waitForExistence(timeout: 5))
        tap("next")
        checkBoard(moves: 0)
        item("board").swipeUp()
        checkBoard(moves: 1)
        tap("home")
        tap("courseList")
        tap("course-first_glide")
        checkBoard(moves: 0)
        item("board").swipeDown()
        checkBoard(moves: 1)
        tap("home")
        ready(app.buttons["start"])
        app.terminate()

        launch(fresh: false)
        tap("courseList")
        tap("course-goal_glide")
        checkBoard(moves: 1)
        // A left swipe only wins Goal Glide from the saved top row.
        item("board").swipeLeft()
        XCTAssertTrue(item("result").waitForExistence(timeout: 5))
    }

    func testHomeResumeKeepsCleanEligibilityAndUndoHistory() {
        launch()
        tap("start")
        checkBoard(moves: 0)
        item("board").swipeDown()
        checkBoard(moves: 1)
        tap("undo")
        checkBoard(moves: 0, clean: false)
        item("board").swipeDown()
        checkBoard(moves: 1, clean: false)
        tap("home")
        ready(app.buttons["start"])
        app.terminate()

        launch(fresh: false)
        tap("start")
        checkBoard(moves: 1, clean: false)
        tap("undo")
        checkBoard(moves: 0, clean: false)
        tap("restart")
        checkBoard(moves: 0)
    }

    func testRevealAndFreshReplay() {
        launch()
        tap("start")
        tap("hint")
        XCTAssertEqual(app.buttons["hint"].label, "Show move")
        tap("hint")
        XCTAssertEqual(app.buttons["hint"].label, "Hide")
        checkBoard(moves: 0)
        item("board").swipeRight()
        ready(item("result"))
        XCTAssertTrue(app.staticTexts["Replay without Show move to earn Solo."].exists)
        tap("replay")
        checkBoard(moves: 0)
        item("board").swipeRight()
        ready(item("result"))
        XCTAssertTrue(app.staticTexts["Solo"].exists)
    }

    func testArrowsWithoutMotion() {
        launch()
        tap("start")
        tap("settings")
        for id in ["motion", "arrows"] {
            let control = app.switches[id].firstMatch
            ready(control)
            control.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        }
        tap("done")
        tap("glide-down")
        checkBoard(moves: 1)
        tap("undo")
        checkBoard(moves: 0, clean: false)
        tap("glide-right")
        ready(item("result"))
    }
}
