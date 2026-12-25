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
        let mini = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "播放页测试")).firstMatch
        if mini.waitForExistence(timeout: 6) { mini.tap() }
        else { point(0.35,0.878).tap() }
        let lyrics = app.buttons["歌词"].firstMatch
        XCTAssertTrue(lyrics.waitForExistence(timeout: 8))
        capture("cover", 4)
        lyrics.tap()
        capture("lyrics", 0.8)
        capture("immersive", 4)
        XCTAssertFalse(lyrics.exists)
        point(0.948,0.627).tap()
        capture("revealed", 0.65)
        XCTAssertTrue(lyrics.exists)
        if lyrics.exists { lyrics.tap() }
        else { point(0.95,0.38).tap(); point(0.22,0.937).tap() }
        capture("return")
        XCTAssertTrue(app.buttons["收起播放器"].exists)
        app.terminate()
        app.launchArguments.append("-testHeadset")
        app.launch()
        let again = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "播放页测试")).firstMatch
        if again.waitForExistence(timeout: 6) { again.tap() }
        else { point(0.35,0.878).tap() }
        XCTAssertTrue(lyrics.waitForExistence(timeout: 8))
        capture("headset", 3)
        lyrics.tap()
        capture("external", 0.85)
        capture("full", 4)
        XCTAssertFalse(lyrics.exists)
    }
}
