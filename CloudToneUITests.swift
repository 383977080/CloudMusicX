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
        let close = app.buttons["收起播放器"].firstMatch
        let thumbnail = app.buttons["返回封面"].firstMatch
        let mini = point(0.32,0.876)
        func checkNoPopup() {
            XCTAssertEqual(app.alerts.count, 0)
            XCTAssertFalse(app.buttons["前往专辑"].exists)
            XCTAssertFalse(app.buttons["正在播放"].exists)
        }
        func openLyrics(_ tag: String) {
            mini.tap()
            guard close.waitForExistence(timeout: 6) else { XCTFail("no player"); capture(tag+"-failed"); return }
            capture(tag,1.8)
            print("PLAYER top control", close.frame, "screen", app.frame)
            XCTAssertTrue(close.isHittable)
            XCTAssertTrue(thumbnail.exists)
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format:"label CONTAINS %@", "正在检查歌词位置")).firstMatch.waitForExistence(timeout: 4))
            checkNoPopup()
        }
        func drag(_ end: Double, velocity: XCUIGestureVelocity) {
            let rect = close.frame
            let start = point(rect.midX/app.frame.width,rect.midY/app.frame.height)
            start.press(forDuration: 0.08, thenDragTo: point(0.50,end), withVelocity: velocity, thenHoldForDuration: 0.1)
        }
        func verifyClosed(_ name: String) {
            capture(name,1.1)
            XCTAssertFalse(close.exists, "player still visible")
            checkNoPopup()
            if close.exists { close.tap(); Thread.sleep(forTimeInterval: 1) }
        }
        capture("01-home",2)
        openLyrics("02-cold")
        capture("03-hidden",3.5)
        let result = close.value as? String ?? ""
        print("AVPlayer clock result (seconds, sample lag, pause drift, seek error, display error)", result)
        XCTAssertTrue(result.hasPrefix("PASS"),result)
        XCTAssertFalse(app.buttons["歌词"].firstMatch.exists)
        if close.exists {
            drag(0.18,velocity: .slow)
            capture("04-cancel",0.9)
            XCTAssertTrue(close.exists)
            checkNoPopup()
            if close.exists { drag(0.82,velocity: .default) }
        }
        verifyClosed("05-down")
        openLyrics("06-warm")
        if close.exists { close.tap() }
        verifyClosed("07-button")
        openLyrics("08-warm")
        if close.exists { drag(0.80, velocity: .fast) }
        verifyClosed("09-fast")
        mini.press(forDuration: 1.2)
        capture("10-menu",0.6)
        let menuItem = app.descendants(matching: .any).matching(NSPredicate(format:"label == %@", "正在播放")).firstMatch
        if menuItem.waitForExistence(timeout: 4) {
            menuItem.tap()
            XCTAssertTrue(close.waitForExistence(timeout: 5))
            capture("11-from-menu",1.3)
            if thumbnail.exists { thumbnail.tap() }
            capture("12-cover",1.0)
            XCTAssertFalse(thumbnail.exists)
            if close.exists { drag(0.84, velocity: .default) }
            verifyClosed("13-cover-down")
        } else { XCTFail("missing context menu command"); point(0.12,0.15).tap() }
        func tab(_ name: String, _ x: Double) {
            let b = app.tabBars.buttons[name].firstMatch
            if b.exists { b.tap() } else { point(x,0.933).tap() }
            Thread.sleep(forTimeInterval: 0.7)
        }
        tab("我的",0.61)
        capture("14-before",1)
        point(0.29,0.71).press(forDuration: 0.06, thenDragTo: point(0.29,0.27))
        capture("15-inline",1)
        let play = app.buttons["mini.playPause"].firstMatch
        let search = app.buttons["mini.search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 4))
        if play.exists && search.exists {
            print("INLINE controls", play.frame, search.frame, "screen",app.frame)
            XCTAssertLessThanOrEqual(play.frame.maxX,search.frame.minX)
            XCTAssertGreaterThanOrEqual(search.frame.width,44)
            XCTAssertTrue(play.isHittable && search.isHittable)
        } else { XCTFail("missing transport or search control") }
        point(0.42,0.936).tap()
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        capture("16-inline-open",1)
        if close.exists { close.tap() }
        verifyClosed("17-inline-return")
        point(0.91,0.933).tap()
        capture("18-search",1.2)
        XCTAssertTrue(app.navigationBars["搜索"].waitForExistence(timeout: 5))
        XCTAssertFalse(close.exists)
        if search.isHittable {
            point(0.094,0.944).tap()
            Thread.sleep(forTimeInterval: 0.8)
        }
        tab("发现",0.16)
        XCTAssertTrue(app.navigationBars["发现"].waitForExistence(timeout: 4))
        capture("19-home",0.6)
        point(0.52,0.69).press(forDuration: 0.05, thenDragTo: point(0.52,0.19), withVelocity: .fast, thenHoldForDuration: 0.05)
        capture("20-discover-inline",1.2)
        XCTAssertTrue(app.navigationBars["发现"].exists)
        guard search.waitForExistence(timeout: 5), play.exists else { XCTFail("missing search or play"); return }
        print("INLINE controls",play.frame,search.frame,app.frame)
        XCTAssertLessThanOrEqual(play.frame.maxX, search.frame.minX)
        XCTAssertTrue(play.isHittable && search.isHittable)
        search.tap()
        capture("21-from-discover",1.0)
        XCTAssertTrue(app.navigationBars["搜索"].waitForExistence(timeout: 5))
        XCTAssertFalse(close.exists)
    }
}
