import XCTest

@MainActor
final class CloudToneUITests: XCTestCase {
    func testMusic() {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages","(zh-Hans)","-AppleLocale","zh_CN"]
        app.launch()
        func capture(_ name: String, _ delay: TimeInterval = 1.5) {
            Thread.sleep(forTimeInterval: delay)
            let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            picture.name = "View-" + name
            picture.lifetime = .keepAlways
            add(picture)
        }
        func point(_ x: Double, _ y: Double) -> XCUICoordinate {
            app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
        }
        let play = app.buttons["mini.playPause"].firstMatch
        let search = app.buttons["mini.search"].firstMatch
        XCTAssertTrue(app.navigationBars["发现"].waitForExistence(timeout: 15))
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        capture("01-start",3)
        func compact(_ name: String) {
            point(0.52,0.69).press(forDuration: 0.05, thenDragTo: point(0.52,0.19), withVelocity: .fast, thenHoldForDuration: 0.05)
            capture(name,1.2)
            XCTAssertTrue(app.navigationBars["发现"].exists)
            guard search.waitForExistence(timeout: 5), play.exists else { XCTFail("buttons missing"); return }
            print("INLINE controls",play.frame,search.frame,app.frame)
            XCTAssertTrue(play.isHittable && search.isHittable)
            XCTAssertLessThanOrEqual(play.frame.maxX,search.frame.minX)
            XCTAssertGreaterThanOrEqual(search.frame.width,44)
        }
        compact("02-compact")
        point(0.52,0.35).press(forDuration: 0.05, thenDragTo: point(0.52,0.84), withVelocity: .slow, thenHoldForDuration: 0.2)
        capture("03-scrolled-top",1.2)
        if search.isHittable {
            print("Tapping minimized system tab to restore")
            point(0.094,0.944).tap()
        }
        capture("03-restored",1.1)
        XCTAssertFalse(search.isHittable)
        compact("04-compact")
        if search.exists { search.tap() }
        capture("05-search",1.1)
        XCTAssertTrue(app.navigationBars["搜索"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["收起播放器"].exists)
    }
}
