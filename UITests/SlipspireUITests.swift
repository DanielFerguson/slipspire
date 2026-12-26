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

    func testArrowsWithoutMotion() throws {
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
        try verifyGoldMedals(clean: false)
        tap("next")
        checkBoard(moves: 0)
    }


    // An accessibility label can say "earned" even if an animation left the
    // star at 5% scale. Inspect each medal, excluding the tally and crown.
    private func verifyGoldMedals(clean: Bool = true) throws {
        for id in ["clear", "target", "clean"] {
            let medal = item("result-" + id)
            ready(medal)
            let earned = id != "clean" || clean
            XCTAssertEqual(medal.label, id.capitalized + (earned ? " star earned" : " star missed"))
            let image = try XCTUnwrap(medal.screenshot().image.cgImage)
            let w = image.width, h = image.height
            var rgba = [UInt8](repeating: 0, count: 4 * w * h)
            try rgba.withUnsafeMutableBytes { storage in
                let context = try XCTUnwrap(CGContext(data: storage.baseAddress, width: w, height: h,
                    bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
            let gold = stride(from: 0, to: rgba.count, by: 4).filter { i in
                rgba[i] > 220 && rgba[i+1] > 138 && rgba[i+1] < 245 && rgba[i+2] < 143
            }
            if earned { XCTAssertGreaterThan(gold.count, w * h / 40, "Missing visible gold for " + id) }
            else { XCTAssertLessThan(gold.count, w * h / 100, "Unexpected gold for " + id) }
        }
    }

    func testMedalsRenderAndNextCourseReplacesTheWholeRun() throws {
        launch()
        tap("start")
        checkBoard(moves: 0)
        item("board").swipeRight()
        ready(item("result"))
        try verifyGoldMedals()
        tap("next")
        checkBoard(moves: 0)
        XCTAssertFalse(item("result").exists)
        XCTAssertFalse(app.buttons["replay"].exists)
        XCTAssertEqual(item("target").value as? String, "2")
        item("board").swipeUp()
        checkBoard(moves: 1)
        item("board").swipeLeft()
        ready(item("result"))
        try verifyGoldMedals()
    }

    func testChapterPagingAndPicker() {
        launch()
        tap("courseList")
        ready(app.buttons["course-first_glide"])
        app.swipeLeft()
        let powder = app.buttons["course-powder_soft_landing"]
        XCTAssertTrue(powder.waitForExistence(timeout: 5))
        XCTAssertTrue(powder.isHittable)
        app.swipeRight()
        ready(app.buttons["course-first_glide"])
        tap("next-foundation")
        XCTAssertTrue(powder.waitForExistence(timeout: 5))
        tap("chapters")
        tap("jump-summit")
        let summit = app.buttons["course-summit_snow_shelf"]
        XCTAssertTrue(summit.waitForExistence(timeout: 5))
        XCTAssertTrue(summit.isHittable)
        tap("previous-summit")
        XCTAssertTrue(app.buttons["next-mechanisms"].waitForExistence(timeout: 5))
    }
}
