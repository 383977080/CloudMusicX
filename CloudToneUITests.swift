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
        func back() {
            let b = app.navigationBars.buttons.firstMatch
            if b.exists { b.tap() }
            Thread.sleep(forTimeInterval: 0.9)
        }
        func shows(_ label: String) -> Bool {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@",label)).firstMatch.waitForExistence(timeout: 3)
        }
        capture("discover",3)
        point(0.657,0.40).tap()
        XCTAssertTrue(app.navigationBars["每日推荐"].waitForExistence(timeout: 4))
        capture("detail",0.8)
        point(0.01,0.43).press(forDuration: 0.1, thenDragTo: point(0.82,0.43), withVelocity: .slow, thenHoldForDuration: 0.7)
        capture("back",0.85)
        if app.navigationBars["每日推荐"].exists { back() }
        tab("私信",0.39)
        capture("inbox",0.8)
        XCTAssertTrue(shows("测试会话"))
        point(0.42,0.24).tap()
        capture("chat",0.8)
        XCTAssertTrue(app.navigationBars["测试会话"].exists)
        if app.navigationBars["测试会话"].exists { back() }
        tab("我的",0.61)
        capture("library",1.3)
        XCTAssertFalse(app.staticTexts["测试用户"].exists)
        tap("设置")
        capture("settings",0.8)
        XCTAssertTrue(shows("退出登录"))
        tap("歌词设置")
        capture("font",0.5)
        if app.navigationBars["歌词设置"].exists { back() }
        tap("音频质量")
        capture("quality",0.5)
        if app.navigationBars["音频质量"].exists { back() }
        if app.buttons["完成"].exists { app.buttons["完成"].firstMatch.tap() }
        Thread.sleep(forTimeInterval: 1.2)
        tab("发现",0.18)
        point(0.51,0.876).press(forDuration: 0.08, thenDragTo: point(0.14,0.876))
        capture("previous",0.7)
        XCTAssertTrue(shows("测试歌曲 1"))
        point(0.14,0.876).press(forDuration: 0.08, thenDragTo: point(0.51,0.876))
        capture("next",0.7)
        XCTAssertTrue(shows("测试歌曲 2"))
        point(0.34,0.876).tap()
        let close = app.buttons["收起播放器"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        capture("cover",1.2)
        let start = point(0.5,0.092)
        start.press(forDuration: 0.16, thenDragTo: point(0.5,0.17), withVelocity: .slow, thenHoldForDuration: 1.35)
        capture("spring",0.8)
        if !close.exists { point(0.34,0.876).tap() }
        tap("歌词")
        capture("lyrics",0.6)
        start.press(forDuration: 0.12, thenDragTo: point(0.5,0.60), withVelocity: .slow, thenHoldForDuration: 1.3)
        capture("dismiss",1)
        XCTAssertFalse(close.exists,"interactive dismissal")
        if close.exists { close.tap(); Thread.sleep(forTimeInterval: 1) }
        point(0.34,0.876).tap()
        capture("reopen",1.5)
        XCTAssertTrue(shows("逐字高亮显示测试"))
        if close.exists { close.tap() }
    }
}
