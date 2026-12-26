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
        app.buttons["收起播放器"].firstMatch.tap()
        capture("discover")
        func check(_ title: String, at x: CGFloat, _ name: String) {
            let center = app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: x, dy: 383))
            print("Tapped at x=\(x), expecting \(title)")
            center.tap()
            capture(name, 0.9)
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 4),name)
            let back = app.navigationBars.buttons.firstMatch
            if back.exists { back.tap() }
            Thread.sleep(forTimeInterval: 0.9)
        }
        // 420 pt display, 20 pt margins, 68% of 380 and 12 pt spacing.
        check("每日推荐", at: 276, "daily-right")
        check("相似歌曲", at: 293, "songs-left")
        check("每日推荐", at: 22, "daily-left")
        for _ in 0..<2 {
            point(0.87,0.42).press(forDuration: 0.12, thenDragTo: point(0.13,0.42))
            Thread.sleep(forTimeInterval: 1.2)
        }
        capture("scrolled")
        check("相似歌曲", at: 127, "songs-right")
        check("相似阵容", at: 144, "lineup-left")
        check("相似阵容", at: 398, "lineup-right")
    }
}
