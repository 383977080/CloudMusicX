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
        func checkCard(_ x: Double, _ y: Double, _ title: String) {
            point(x,y).tap()
            let opened = app.navigationBars[title].waitForExistence(timeout: 4)
            XCTAssertTrue(opened, "Failed tap on " + title)
            if opened { back() } else { capture("Failed-" + title,0.3) }
        }
        capture("discover",3)
        checkCard(0.36,0.41,"每日推荐")
        checkCard(0.657,0.41,"每日推荐")
        checkCard(0.72,0.41,"相似歌曲")
        checkCard(0.24,0.75,"歌单")
        point(0.36,0.41).press(forDuration: 1.1)
        capture("menu",0.6)
        XCTAssertTrue(shows("查看每日推荐"))
        point(0.06,0.12).tap()
        Thread.sleep(forTimeInterval: 0.8)
        tab("我的",0.61)
        capture("library",1)
        checkCard(0.17,0.266,"我喜欢的音乐")
        checkCard(0.5,0.266,"自建歌单")
        checkCard(0.83,0.266,"收藏歌单")
        checkCard(0.27,0.536,"专辑")
        point(0.29,0.71).press(forDuration: 0.05, thenDragTo: point(0.29,0.27))
        capture("minimized",1)
        point(0.29,0.26).press(forDuration: 0.05, thenDragTo: point(0.29,0.79))
        Thread.sleep(forTimeInterval: 1.1)
        capture("beforeTab",0.4)
        tab("发现",0.18)
        if !app.navigationBars["发现"].exists { tab("发现",0.18) }
        XCTAssertTrue(app.navigationBars["发现"].waitForExistence(timeout: 4))
        point(0.24,0.876).press(forDuration: 0.09, thenDragTo: point(0.84,0.876))
        capture("noSwipe",0.7)
        point(0.58,0.876).press(forDuration: 0.09, thenDragTo: point(0.20,0.876))
        Thread.sleep(forTimeInterval: 0.7)
        XCTAssertTrue(shows("测试歌曲 2"))
        let close = app.buttons["收起播放器"].firstMatch
        XCTAssertFalse(close.exists)
        if close.exists { close.tap(); Thread.sleep(forTimeInterval: 1) }
        point(0.36,0.876).press(forDuration: 1)
        capture("miniMenu",1)
        XCTAssertTrue(shows("上一首"))
        point(0.07,0.17).tap()
        capture("returned",0.8)
        point(0.36,0.41).tap()
        XCTAssertTrue(app.navigationBars["每日推荐"].waitForExistence(timeout: 4))
        point(0.01,0.43).press(forDuration: 0.1, thenDragTo: point(0.82,0.43), withVelocity: .slow, thenHoldForDuration: 0.7)
        Thread.sleep(forTimeInterval: 1.0)
        if app.navigationBars["每日推荐"].exists { back() }
        point(0.34,0.876).tap()
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        capture("cover",1.1)
        let start = point(0.5,0.092)
        start.press(forDuration: 0.16, thenDragTo: point(0.5,0.17), withVelocity: .slow, thenHoldForDuration: 0.7)
        capture("spring",0.8)
        XCTAssertTrue(close.exists)
        if !close.exists { point(0.34,0.876).tap() }
        tap("歌词")
        capture("lyrics",1.0)
        capture("immersive",4.0)
        start.press(forDuration: 0.12, thenDragTo: point(0.5,0.48), withVelocity: .slow, thenHoldForDuration: 0.6)
        capture("dismiss",1)
        XCTAssertFalse(close.exists,"interactive dismissal")
        if close.exists { close.tap(); Thread.sleep(forTimeInterval: 1) }
        point(0.34,0.876).tap()
        capture("reopen",1.5)
        XCTAssertTrue(shows("正在检查歌词位置"))
        if close.exists { close.tap() }
    }
}
