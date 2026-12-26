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
        let next = app.buttons["mini.next"].firstMatch
        let close = app.buttons["收起播放器"].firstMatch
        func verify(_ tag: String, inline: Bool) {
            let end = inline ? search : next
            guard end.waitForExistence(timeout: 5), play.exists else {
                capture(tag + "-missing")
                XCTFail("missing control " + tag)
                return
            }
            capture(tag,0.85)
            let p = play.frame
            let e = end.frame
            print("FRAMES",tag, p,e,app.frame)
            XCTAssertGreaterThanOrEqual(e.minX - p.maxX, 7.5)
            XCTAssertEqual(p.midY, e.midY, accuracy: 1)
            XCTAssertTrue(play.isHittable && end.isHittable)
            XCTAssertGreaterThanOrEqual(e.width,44)
            XCTAssertGreaterThanOrEqual(p.width,44)
            XCTAssertFalse((inline ? next : search).exists)
        }
        func scroll(_ velocity: XCUIGestureVelocity) {
            point(0.49,0.69).press(forDuration: 0.05, thenDragTo: point(0.49,0.19), withVelocity: velocity, thenHoldForDuration: 0.04)
        }
        func restore() {
            if search.exists && search.isHittable {
                point(0.092,0.943).tap()
                Thread.sleep(forTimeInterval: 0.8)
            }
        }
        func openSearch(_ tag: String) {
            if search.exists && search.isHittable { search.tap() }
            XCTAssertTrue(app.navigationBars["搜索"].waitForExistence(timeout: 6))
            XCTAssertFalse(close.exists)
            capture(tag,0.7)
        }
        XCTAssertTrue(app.navigationBars["发现"].waitForExistence(timeout: 15))
        verify("01-home",inline:false)
        scroll(.fast)
        verify("02-fast",inline:true)
        openSearch("03-search")
        restore()
        point(0.61,0.94).tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 5))
        verify("04-library",inline:false)
        scroll(.slow)
        verify("05-slow",inline:true)
        point(0.4,0.938).tap()
        XCTAssertTrue(close.waitForExistence(timeout: 6))
        capture("06-player",1.3)
        if close.exists { close.tap() }
        verify("07-back",inline:true)
        point(0.51,0.21).press(forDuration: 0.06, thenDragTo: point(0.51,0.81), withVelocity:.fast, thenHoldForDuration: 0.1)
        capture("08-down",0.8)
        restore()
        verify("09-restored",inline:false)
        scroll(.default)
        verify("10-again",inline:true)
        openSearch("11-search")
    }
}
