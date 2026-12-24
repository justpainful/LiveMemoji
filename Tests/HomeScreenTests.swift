import XCTest

/// Puts the widgets on the Home Screen the way a person does, and takes pictures.
final class HomeScreenTests: XCTestCase {
    private let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testWidgets() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-standin"]
        app.launch()
        sleep(12)
        XCUIDevice.shared.press(.home)
        sleep(2)
        let pages = ProcessInfo.processInfo.environment["QUICK"] == nil ? [1, 0, 3, 10] : [1, 0]
        for (turn, page) in pages.enumerated() {                              // places in the gallery: made medium, made small, face small, sleep
            home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62)).press(forDuration: 2)
            sleep(1)
            let edit = home.buttons["Edit"].firstMatch
            guard edit.waitForExistence(timeout: 6) else { picture("no-edit-\(turn)"); print(home.debugDescription); return XCTFail("no Edit") }
            edit.tap()
            let add = home.buttons["Add Widget"].firstMatch
            guard add.waitForExistence(timeout: 6) else { picture("no-add-\(turn)"); print(home.debugDescription); return XCTFail("no Add Widget") }
            add.tap()
            let search = home.searchFields.firstMatch
            guard search.waitForExistence(timeout: 10) else { picture("no-search-\(turn)"); print(home.debugDescription); return XCTFail("no search") }
            search.tap()
            search.typeText("Alike")
            sleep(3)
            picture("search-\(turn)")
            let found = home.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Alike' AND NOT (identifier CONTAINS 'Icon')"))
            let row = home.collectionViews.cells.matching(NSPredicate(format: "label CONTAINS 'Alike'")).firstMatch
            if row.waitForExistence(timeout: 5) { row.tap() } else if found.firstMatch.exists { found.element(boundBy: found.count - 1).tap() } else { picture("no-row"); print(home.debugDescription); return XCTFail("no row") }
            sleep(3)
            if pages.count == 2, turn == 0 {                                         // every trial, one picture each
                for n in 0..<6 { sleep(2); picture("trial-\(n)"); home.swipeLeft(); usleep(600_000) }
                for _ in 0..<5 { home.swipeRight(); usleep(600_000) }
            } else {
                for _ in 0..<page { home.swipeLeft(); usleep(600_000) }
            }
            sleep(1)
            picture("gallery-\(turn)")
            let put = home.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch
            guard put.waitForExistence(timeout: 5) else { picture("no-put"); print(home.debugDescription); return XCTFail("no put") }
            put.tap()
            sleep(3)
            let done = home.buttons["Done"].firstMatch
            if done.waitForExistence(timeout: 4) { done.tap() } else { XCUIDevice.shared.press(.home) }
            sleep(2)
            picture("home-\(turn)")
        }
        for n in 1...(pages.count == 2 ? 1 : 4) { sleep(20); picture("home-final-\(n)") }
    }
}
