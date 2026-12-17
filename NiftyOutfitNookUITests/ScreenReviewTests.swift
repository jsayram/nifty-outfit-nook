import XCTest

/// N5: what the screen review found, checked in the running app: messages that never showed, an
/// empty state where an error belonged, main buttons off the screen, and empty pickers with no way
/// on. The models and words behind them are package tests.
final class ScreenReviewTests: XCTestCase {
    static let wait = uiTestWait

    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: Failures that say so

    /// 2.3.2: a picked photo that can't be read goes back to the sheet's first step with the message
    /// in view. It used to be cleared on the way.
    @MainActor
    func testATryOnPhotoThatCantBeReadSaysSo() {
        let app = launch(["-closet", "own", "-fake-picked-photo", "g-black-tee", "-fail", "photo"])
        app.buttons["home.profile"].tapUntil(app.navigationBars["Profile"], appears: Self.wait)
        let row = app.buttons["profile.tryOnPhoto"]
        app.reveal(row, timeout: Self.wait)
        let choose = app.buttons["tryOnPhoto.chooseOwn"]
        row.tapUntil(choose, appears: Self.wait)
        app.reveal(choose, timeout: Self.wait)
        let failed = element("tryOnPhoto.failed", in: app)
        choose.tapUntil(failed, appears: Self.wait)
        XCTAssertEqual(failed.label, "Couldn’t save that. Try again.")
        Screenshots.save(app, as: "n5-2.3.2-failed")
    }

    /// 2.1.8.4: when the closet can't be read, the Saved tab says so too, and Try again brings her
    /// saved looks back.
    @MainActor
    func testTheSavedTabSaysItDidntLoad() {
        let app = launch(["-fixtures", "demo", "-fail", "closet-load", "-faults-wait"])
        let go = app.buttons["styleMe.go"]
        app.buttons["home.laptop"].tapUntil(go, appears: Self.wait)
        XCTAssertTrue(go.waitUntil(NSPredicate(format: "enabled == true"), timeout: Self.wait))
        armFaults()
        let saved = app.buttons["results.tab.saved"]
        go.tapUntil(saved, appears: Self.wait)
        saved.tapUntil(app.staticTexts["Saved looks didn’t load"], appears: Self.wait)
        XCTAssertTrue(app.buttons["Try again"].exists)
        XCTAssertFalse(element("results.saved.empty", in: app).exists)
        Screenshots.save(app, as: "n5-2.1.8.4-failed")
    }

    /// An Undo that fails says so and can be tried again. Here it's a piece taken out of a suitcase;
    /// every Undo uses the same helper.
    @MainActor
    func testAFailedUndoSaysSo() {
        let app = launch(["-fixtures", "demo", "-fail", "suitcases.add", "-toasts-stay"])
        openSuitcases(in: app)
        let remove = app.buttons.matching(NSPredicate(format: "identifier ENDSWITH '.remove'")).firstMatch
        app.buttons.matching(NSPredicate(format: "identifier ENDSWITH '.open'")).firstMatch
            .tapUntil(remove, appears: Self.wait)
        app.reveal(remove, timeout: Self.wait)
        let undo = app.buttons["Undo"]
        remove.tapUntil(undo, appears: Self.wait)
        let message = app.staticTexts["Couldn’t undo that. Try again."]
        undo.tapUntil(message, appears: Self.wait)
        XCTAssertTrue(app.buttons["Undo"].exists, "The failure has no way to try again")
        Screenshots.save(app, as: "n5-undo-failed")
    }

    /// 3.6.1: a suitcase that can't be saved says so under its name.
    @MainActor
    func testASuitcaseThatDidntSaveSaysSo() {
        let app = launch(["-fixtures", "demo", "-fail", "suitcases-save"])
        openSuitcases(in: app)
        let name = app.textFields["field.suitcaseEditor.name"]
        app.buttons["suitcases.add"].tapUntil(name, appears: Self.wait)
        name.tapUntilFocused(timeout: Self.wait)
        name.typeTextAndWait("Lake house", timeout: Self.wait)
        let failed = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "That didn’t save. Nothing changed.")).firstMatch
        app.buttons["suitcaseEditor.save"].tapUntil(failed, appears: Self.wait)
        Screenshots.save(app, as: "n5-3.6.1-saveFailed")
    }

    /// 2.6.1: a deletion that didn't finish scrolls up to say so, and counts what's left.
    @MainActor
    func testADeletionThatDidntFinishSaysSoInView() {
        let app = launch(["-fixtures", "demo", "-fail", "closet-save"])
        app.buttons["home.privacyDrawer"].tapUntil(app.navigationBars["Privacy and terms"], appears: Self.wait)
        let row = app.buttons["privacy.deleteData"]
        app.reveal(row, timeout: Self.wait)
        row.tapUntil(app.navigationBars["Delete my data"], appears: Self.wait)
        let delete = app.buttons["deleteData.delete"]
        app.reveal(delete, timeout: Self.wait)
        let alert = app.alerts["Delete everything?"]
        delete.tapUntil(alert, appears: Self.wait)
        alert.buttons["Delete everything"].tapUntilGone(timeout: Self.wait)
        let result = element("deleteData.incomplete", in: app)
        XCTAssertTrue(result.waitUntilExists(timeout: Self.wait), "No message")
        let window = app.windows.firstMatch.frame
        XCTAssertTrue(
            waitUntilTrue(timeout: Self.wait) { result.exists && window.contains(result.frame) },
            "The message is off the screen: \(result.frame)")
        let looksGone = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "0 looks"))
        XCTAssertTrue(looksGone.firstMatch.waitUntilExists(timeout: Self.wait), "The counts are from before")
        Screenshots.save(app, as: "n5-2.6.1-incomplete")
    }

    /// 5.6: a try-on that fails after she left the sheet says so in the banner.
    @MainActor
    func testATryOnThatFailsAfterSheLeavesShowsTheBanner() throws {
        try skipOnPullRequests("A seeded closet and a job that fails slowly; RealTryOnModelTests covers the banner.")
        let app = launch(["-closet", "own", "-seed-tryon", "-cloud-tryon", "slow-fails", "-subscription", "active"])
        let tryOn = app.buttons["lookDetail.tryOn"]
        let frame = app.buttons.matching(NSPredicate(format: "label == %@", "Saved look: Sweater and trousers"))
            .firstMatch
        frame.tapUntil(tryOn, appears: Self.wait)
        app.reveal(tryOn, timeout: Self.wait)
        let make = app.buttons["tryOn.make"]
        tryOn.tapUntil(make, appears: Self.wait)
        let allow = app.buttons["tryOnConsent.allow"]
        let leave = app.buttons["tryOn.leave"]
        make.tapUntil(timeout: Self.wait, else: "Nothing started") { allow.exists || leave.exists }
        if allow.exists { allow.tapUntil(leave, appears: Self.wait) }
        leave.tapUntilGone(timeout: Self.wait)
        let left = Date.now
        let banner = app.buttons["jobs.banner"]
        XCTAssertTrue(banner.waitUntilExists(timeout: 90), "No banner")
        print("N5 banner after \(Date.now.timeIntervalSince(left)) s")
        XCTAssertEqual(banner.label, "Your try-on picture didn’t finish, Tap to try again.")
        Screenshots.save(app, as: "n5-5.6-tryOnFailed")
    }

    // MARK: Main buttons in view

    /// 2.1, 4.1.3: the main button shows whole, over the tab bar, before any scrolling.
    @MainActor
    func testTheMainButtonsShowWithoutScrolling() {
        let app = launch(["-fixtures", "demo"])
        let go = app.buttons["styleMe.go"]
        app.buttons["home.laptop"].tapUntil(go, appears: Self.wait)
        assertClearOfTabBar(go, in: app)
        Screenshots.save(app, as: "n5-2.1")

        let swap = app.buttons["results.swap"]
        go.tapUntil(swap, appears: Self.wait)
        app.reveal(swap, timeout: Self.wait)
        let use = app.buttons["swap.use"]
        swap.tapUntil(use, appears: Self.wait)
        assertClearOfTabBar(use, in: app)
        assertClearOfTabBar(app.buttons["swap.keep"], in: app)
        Screenshots.save(app, as: "n5-4.1.3")
        // What's under the pinned buttons can still be reached.
        app.reveal(app.buttons["swap.remove"], timeout: Self.wait)
        Screenshots.save(app, as: "n5-4.1.3-end")
    }

    /// 3.6 with no suitcases: "+ Add a suitcase" shows whole.
    @MainActor
    func testAddASuitcaseShowsWithoutScrolling() {
        let app = launch(["-fixtures", "demo:suitcases=none"])
        openSuitcases(in: app)
        let add = app.buttons["suitcases.add.empty"]
        XCTAssertTrue(add.waitUntilExists(timeout: Self.wait))
        assertClearOfTabBar(add, in: app)
        Screenshots.save(app, as: "n5-3.6-none")
    }

    // MARK: Ways on from an empty closet

    /// 3.6.3.2, 4.3.1 and All with no looks: each has a button that opens what it talks about.
    @MainActor
    func testEmptyListsLeadSomewhere() {
        let app = launch(["-fixtures", "empty"])
        let addPiece = app.navigationBars["Add a piece"]

        // An empty Closet has no Suitcases tile, so this goes in from Home's suitcase.
        app.buttons["home.suitcase"].tapUntil(app.navigationBars["Suitcases"], appears: Self.wait)
        let name = app.textFields["field.suitcaseEditor.name"]
        app.buttons["suitcases.add"].tapUntil(name, appears: Self.wait)
        name.tapUntilFocused(timeout: Self.wait)
        name.typeTextAndWait("Weekend", timeout: Self.wait)
        let fromPacking = app.buttons["packing.addPiece"]
        app.buttons["suitcaseEditor.save"].tapUntil(fromPacking, appears: Self.wait)
        Screenshots.save(app, as: "n5-3.6.3.2-empty")
        fromPacking.tapUntil(addPiece, appears: Self.wait)
        XCTAssertTrue(app.buttons["addPiece.words"].waitUntilExists(timeout: Self.wait))

        let saved = app.tabBars.firstMatch.buttons["Saved Looks"]
        saved.tapUntilSelected(timeout: Self.wait)
        app.buttons["savedLooks.scope.all"].tapUntil(
            app.buttons["savedLooks.emptyAll.styleMe"], appears: Self.wait)
        Screenshots.save(app, as: "n5-4-all-empty")
        app.buttons["savedLooks.emptyAll.styleMe"].tapUntil(app.navigationBars["Style Me"], appears: Self.wait)
        app.goBack(from: "Style Me", to: "Saved Looks", timeout: Self.wait)

        let add = app.buttons["builder.add"]
        app.buttons["savedLooks.makeYourOwn"].tapUntil(add, appears: Self.wait)
        let fromPicker = app.buttons["picker.addPiece"]
        add.tapUntil(fromPicker, appears: Self.wait)
        Screenshots.save(app, as: "n5-4.3.1-empty")
        fromPicker.tapUntil(addPiece, appears: Self.wait)
    }

    // MARK: Helpers

    @MainActor
    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = UITestLaunch.standard + extra
        app.launch()
        XCTAssertTrue(app.buttons["home.laptop"].waitUntilExists(timeout: Self.wait), "Home didn't open")
        return app
    }

    @MainActor
    private func openSuitcases(in app: XCUIApplication) {
        app.tabBars.firstMatch.buttons["Closet"].tapUntilSelected(timeout: Self.wait)
        let suitcases = app.buttons["closet.suitcases"]
        app.reveal(suitcases, timeout: Self.wait)
        suitcases.tapUntil(app.navigationBars["Suitcases"], appears: Self.wait)
    }

    @MainActor
    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    @MainActor
    private func assertClearOfTabBar(
        _ button: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(button.waitUntilHittable(timeout: Self.wait), "\(button) isn't in view", file: file, line: line)
        XCTAssertLessThanOrEqual(
            button.frame.maxY, app.tabBars.firstMatch.frame.minY, "\(button) runs under the tab bar", file: file,
            line: line)
    }

    /// Starts the faults of an app launched with `-faults-wait` (`DebugFaults.armNotification`).
    private func armFaults() {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName("com.jsayram.niftyoutfitnook.debug.faults" as CFString), nil, nil, true)
    }
}
