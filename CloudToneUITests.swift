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
        let next = app.buttons["mini.next"].firstMatch
        let close = app.buttons["收起播放器"].firstMatch
        let search = app.tabBars.buttons["搜索"].firstMatch
        func verify(_ tag: String, inline: Bool) {
            capture(tag,1)
            guard play.waitForExistence(timeout: 5) else {
                XCTFail("missing play control " + tag)
                return
            }
            let p = play.frame
            let width = app.frame.width
            print("FRAMES",tag, p,app.frame)
            XCTAssertGreaterThanOrEqual(p.width,44)
            XCTAssertTrue(play.isHittable)
            XCTAssertEqual(next.exists,!inline)
            XCTAssertFalse(app.buttons["mini.search"].exists)
            if inline {
                XCTAssertGreaterThan(p.midX,width * 0.62)
                XCTAssertLessThan(p.maxX,width * 0.795)
                if search.exists {
                    let s = search.frame
                    print("SEARCH",tag, s)
                    XCTAssertLessThan(p.maxX,s.minX)
                    XCTAssertEqual(p.midY,s.midY,accuracy: 4)
                }
            }
        }
        func scroll(_ velocity: XCUIGestureVelocity) {
            point(0.49,0.69).press(forDuration: 0.05, thenDragTo: point(0.49,0.19), withVelocity: velocity, thenHoldForDuration: 0.04)
        }
        func restore() {
            if !next.exists {
                point(0.12,0.942).tap()
                Thread.sleep(forTimeInterval: 1.2)
            }
        }
        func openSearch(_ tag: String) {
            point(0.88,0.942).tap()
            XCTAssertTrue(app.navigationBars["搜索"].waitForExistence(timeout: 6))
            XCTAssertFalse(close.exists)
            capture(tag,0.85)
        }
        XCTAssertTrue(app.navigationBars["发现"].waitForExistence(timeout: 15))
        verify("01-home",inline:false)
        scroll(.fast)
        verify("02-fast",inline:true)
        restore()
        verify("03-expanded",inline:false)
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
        openSearch("08-search")
    }
}
