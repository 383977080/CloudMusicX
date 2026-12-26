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
        func visible(_ title: String) -> Bool {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", title))
                .firstMatch.waitForExistence(timeout: 4)
        }
        func press(_ x: Double, _ y: Double, _ name: String, _ expected: String) {
            point(x,y).press(forDuration: 1.1)
            capture(name, 0.75)
            XCTAssertTrue(visible(expected),name)
            point(0.04,0.095).tap()
            Thread.sleep(forTimeInterval: 0.8)
        }
        func settings(_ name: String) {
            let button = app.buttons["设置"].firstMatch
            if button.waitForExistence(timeout: 4) { button.tap() }
            else { point(0.90,0.095).tap() }
            capture(name)
            XCTAssertTrue(visible("CloudMusicX"))
            if name != "guest" {
                XCTAssertTrue(visible("10101"))
                XCTAssertTrue(visible("Lv.6"))
            } else { XCTAssertTrue(visible("登录网易云音乐")) }
            let cancel = app.buttons["取消"].firstMatch
            if cancel.exists { cancel.tap() }
            Thread.sleep(forTimeInterval: 0.8)
        }
        capture("discover", 4)
        point(0.51,0.876).press(forDuration: 0.08, thenDragTo: point(0.14,0.876))
        capture("left",0.65)
        XCTAssertTrue(visible("测试歌曲 1"))
        point(0.14,0.876).press(forDuration: 0.08, thenDragTo: point(0.51,0.876))
        capture("right",0.65)
        XCTAssertTrue(visible("测试歌曲 2"))
        press(0.37,0.876,"mini","上一首")
        point(0.35,0.876).tap()
        let close = app.buttons["收起播放器"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 4))
        if close.exists { close.tap() }
        Thread.sleep(forTimeInterval: 1)
        press(0.36,0.43,"daily","查看每日推荐")
        press(0.24,0.762,"radar","分享歌单")
        settings("settings")
        let library = app.tabBars.buttons["我的"].firstMatch
        if library.exists { library.tap() } else { point(0.5,0.937).tap() }
        capture("library")
        press(0.18,0.34,"likes","查看喜欢的音乐")
        press(0.5,0.34,"created","查看自建歌单")
        press(0.28,0.67,"album","分享专辑")
        settings("profile")
        let history = app.buttons["最近播放"].firstMatch
        if history.exists { history.tap() } else { point(0.77,0.095).tap() }
        capture("history")
        XCTAssertTrue(app.navigationBars["最近播放"].waitForExistence(timeout: 4))
        app.terminate()
        app.launchArguments.append("-guest")
        app.launch()
        settings("guest")
    }
}
