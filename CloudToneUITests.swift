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
        func tab(_ name: String, _ x: Double) {
            let button = app.tabBars.buttons[name].firstMatch
            if button.waitForExistence(timeout: 4) { button.tap() }
            else { point(x, 0.936).tap() }
        }
        func back() {
            let button = app.navigationBars.buttons.firstMatch
            if button.waitForExistence(timeout: 3) { button.tap() } else { point(0.08,0.095).tap() }
        }

        tab("我的", 0.5)
        capture("library", 4)
        XCTAssertTrue(app.staticTexts["最近添加"].waitForExistence(timeout: 5))
        point(0.24,0.63).tap()
        capture("album", 6)
        back()
        point(0.18,0.31).tap()
        capture("playlist")
        XCTAssertEqual(app.textFields.count, 0)
        let sort = app.buttons["排序方式"].firstMatch
        if sort.waitForExistence(timeout: 4) { sort.tap() } else { point(0.91,0.093).tap() }
        capture("sort")
        let option = app.buttons["歌曲名"].firstMatch
        if option.waitForExistence(timeout: 3) { option.tap() } else { point(0.1,0.75).tap() }
        point(0.55,0.74).press(forDuration: 0.08, thenDragTo: point(0.55,0.32))
        capture("scrolled", 3)
        app.swipeDown()
        app.swipeDown()
        capture("expanded")
        back()
        tab("搜索",0.8)
        capture("search", 3)
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        if field.exists { field.tap() } else { point(0.26,0.16).tap() }
        capture("focused")
        let cancel = app.buttons["取消搜索"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        if cancel.exists { cancel.tap() }
        capture("cancelled")
    }
}
