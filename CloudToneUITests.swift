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
        func tap(_ label: String) {
            let item = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@",label)).firstMatch
            if item.waitForExistence(timeout: 4) { item.tap() }
            else { XCTFail("Missing " + label) }
            Thread.sleep(forTimeInterval: 0.7)
        }
        func tab(_ name: String, _ x: Double) {
            let b = app.tabBars.buttons[name].firstMatch
            if b.exists { b.tap() } else { point(x,0.933).tap() }
            Thread.sleep(forTimeInterval: 0.7)
        }
        func shows(_ label: String) -> Bool {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@",label)).firstMatch.waitForExistence(timeout: 3)
        }
        capture("01-discover",2.5)
        point(0.90,0.105).tap()
        capture("01b-settings",1.1)
        if app.navigationBars["设置"].exists {
            app.swipeUp()
            capture("01c-about",0.9)
            XCTAssertTrue(shows("CloudMusicX是一款第三方网易云音乐"))
            tap("取消")
        } else { XCTFail("settings avatar") }
        tab("我的",0.61)
        capture("02-library",0.8)
        point(0.29,0.71).press(forDuration: 0.05, thenDragTo: point(0.29,0.27))
        capture("03-minimized",1)
        let close = app.buttons["收起播放器"].firstMatch
        point(0.40,0.934).tap()
        capture("04-open",1)
        if !close.exists { point(0.34,0.876).tap() }
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        point(0.27,0.62).tap()
        capture("05-title",0.8)
        XCTAssertTrue(shows("前往专辑"))
        tap("前往艺人")
        capture("06-artist",0.8)
        XCTAssertTrue(shows("艺人热门曲目"))
        tap("关闭")
        tap("歌词")
        capture("07-lyrics",0.8)
        point(0.36,0.162).tap()
        capture("08-credits",0.7)
        tap("前往专辑")
        capture("09-album",0.8)
        XCTAssertTrue(shows("示例专辑曲目"))
        tap("关闭")
        tap("返回封面")
        capture("10-cover",0.8)
        XCTAssertFalse(app.buttons["返回封面"].firstMatch.exists)
        tap("歌词")
        capture("11-immersive",4)
        let start = point(0.5,0.092)
        start.press(forDuration: 0.12, thenDragTo: point(0.5,0.48), withVelocity: .slow, thenHoldForDuration: 0.4)
        capture("12-dismiss",1)
        XCTAssertFalse(close.exists,"interactive dismissal")
        if close.exists { close.tap(); Thread.sleep(forTimeInterval: 1) }
        point(0.39,0.934).tap()
        if !close.waitForExistence(timeout: 2) { point(0.34,0.876).tap() }
        capture("13-reopen",1.2)
        XCTAssertTrue(shows("正在检查歌词位置"))
        Thread.sleep(forTimeInterval: 3.5)
        point(0.84,0.52).tap()
        Thread.sleep(forTimeInterval: 0.35)
        XCTAssertTrue(app.buttons["歌词"].firstMatch.exists)
        point(0.226,0.913).tap()
        capture("14-cover",0.8)
        XCTAssertFalse(app.buttons["返回封面"].firstMatch.exists)
        tap("歌词")
        tap("返回封面")
        if close.exists { close.tap() }
        capture("15-return",0.8)
        XCUIDevice.shared.press(.home)
        capture("16-icon",1.6)
    }
}
