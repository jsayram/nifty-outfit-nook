import XCTest

/// Xcode's accessibility audit (`performAccessibilityAudit`) on every main screen, at the default
/// text size: one audit per screen on every pull request. `AccessibilityAuditLargeTextTests` runs
/// the same walk at the largest size (AX5), in the full suite only.
///
/// The audit is the closest thing to a VoiceOver pass a UI test can run: it checks contrast,
/// elements VoiceOver can't find, hit regions under 44 points, missing or poor labels, Dynamic
/// Type, clipped text and traits, on whatever is on screen when it runs. It can't move VoiceOver
/// or hear it, so `docs/accessibility-audit.md` lists what still needs a device.
///
/// An issue fails the test unless `AuditExclusions` names it with a reason.
class AccessibilityAuditTests: XCTestCase {
    static let wait = uiTestWait

    /// The text size these tests run at, or nil for the simulator's default.
    class var textSize: String? { nil }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: The walks

    /// The welcome and the four onboarding steps.
    @MainActor
    func testOnboarding() throws {
        let app = launch(
            ["-onboarding", "reset", "-tour", "off", "-fixtures", "demo"] + UITestLaunch.animationsOff
                + UITestLaunch.fakeBackend)
        XCTAssertTrue(app.buttons["welcome.getStarted"].waitUntilExists(timeout: Self.wait), "No welcome")
        try audit("Welcome", in: app)
        open("welcome.getStarted", showing: app.navigationBars["Your name"], in: app)
        try audit("Onboarding: your name", in: app)
        for title in ["Your closet stays here", "How you like clothes to fit", "Choose a starting closet"] {
            open("onboarding.continue", showing: app.navigationBars[title], in: app)
            try audit("Onboarding: \(title)", in: app)
        }
    }

    /// Home, then Home with its quick tour on the first step.
    @MainActor
    func testHomeAndItsTour() throws {
        let app = launch(UITestLaunch.standard + ["-fixtures", "demo"])
        XCTAssertTrue(app.navigationBars["Home"].waitUntilExists(timeout: Self.wait))
        try audit("Home", in: app)
        app.terminate()

        let toured = launch(
            UITestLaunch.skipOnboarding + UITestLaunch.fakeBackend + ["-tour", "off,home", "-fixtures", "demo"])
        XCTAssertTrue(element("tour.card", in: toured).waitUntilExists(timeout: Self.wait), "No tour")
        try audit("Home's tour", in: toured)
    }

    /// The weather sheet Home's window opens (N10, D32), with sample weather.
    ///
    /// Audited at its full height. At the medium height Xcode 27.1's audit on the iOS 27.0 runtime
    /// reports every line of a sheet as clipped, the Laundry sheet included, though the words are
    /// whole on screen (checked 18 December 2026).
    @MainActor
    func testTodaysWeather() throws {
        let app = launch(UITestLaunch.standard + ["-fixtures", "demo:weather=rain"])
        let forecast = element("weather.about.forecast", in: app)
        open("home.window", showing: forecast, in: app)
        // Drag the sheet up by its title, which sits above the part that scrolls.
        let title = app.staticTexts["Today’s weather"].firstMatch
        let start = title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)))
        XCTAssertTrue(
            waitUntilTrue(timeout: Self.wait) { title.frame.minY < app.frame.height * 0.25 }, "Sheet stayed short")
        try audit("Today's weather", in: app)
    }

    /// Closet, a piece, Suitcases, a suitcase, Laundry, and Add a piece and its form.
    @MainActor
    func testClosetAndItsScreens() throws {
        let app = launch(UITestLaunch.standard + ["-fixtures", "demo:laundry=some"])
        app.tabBars.firstMatch.buttons["Closet"].tapUntilSelected(timeout: Self.wait)
        XCTAssertTrue(element("closet.count", in: app).waitUntilExists(timeout: Self.wait))
        try audit("Closet", in: app)

        open("closet.garment.g-navy-trousers", showing: element("garment.name", in: app), in: app)
        try audit("A piece", in: app)
        app.goBack(from: app.navigationBars.element(boundBy: 0).identifier, to: "Closet", timeout: Self.wait)

        open("closet.suitcases", showing: app.navigationBars["Suitcases"], in: app)
        try audit("Suitcases", in: app)
        open("suitcases.row.s-weekend.open", showing: element("suitcase.count", in: app), in: app)
        try audit("A suitcase", in: app)
        app.navigationBars.firstMatch.buttons.firstMatch.tapUntil(app.navigationBars["Suitcases"], appears: Self.wait)
        app.goBack(from: "Suitcases", to: "Closet", timeout: Self.wait)

        open("closet.laundry", showing: app.navigationBars["Laundry"], in: app)
        try audit("Laundry", in: app)
        app.goBack(from: "Laundry", to: "Closet", timeout: Self.wait)

        open("closet.addPiece", showing: app.buttons["addPiece.words"], in: app)
        try audit("Add a piece", in: app)
        open("addPiece.words", showing: app.buttons["words.continue"], in: app)
        open("words.continue", showing: element("field.name", in: app), in: app)
        try audit("Add a piece: the form", in: app)
    }

    /// Style Me, Your looks (Today and Saved) and Swap a piece.
    @MainActor
    func testStyleMeAndYourLooks() throws {
        let app = launch(UITestLaunch.standard + ["-fixtures", "demo"])
        open("home.laptop", showing: app.navigationBars["Style Me"], in: app)
        try audit("Style Me", in: app)
        open("styleMe.go", showing: app.buttons["results.version.simple"], in: app)
        try audit("Your looks", in: app)
        open("results.swap", showing: app.navigationBars["Swap a piece"], in: app)
        try audit("Swap a piece", in: app)
        app.goBack(from: "Swap a piece", to: "Your looks", timeout: Self.wait)
        let saved = app.buttons["results.tab.saved"]
        reveal(saved, in: app)
        saved.tapUntilSelected(timeout: Self.wait)
        try audit("Your looks: Saved", in: app)
    }

    /// Saved Looks, on All with its Not saved tag and Save look (Phase 21c), a look, the Pictures
    /// tab and a picture.
    @MainActor
    func testSavedLooksAndPictures() throws {
        let app = launch(UITestLaunch.standard + ["-fixtures", "demo"])
        app.tabBars.firstMatch.buttons["Saved Looks"].tapUntilSelected(timeout: Self.wait)
        XCTAssertTrue(app.searchFields.firstMatch.waitUntilExists(timeout: Self.wait))
        try audit("Saved Looks", in: app)
        let all = app.buttons["savedLooks.scope.all"]
        reveal(all, in: app)
        all.tapUntilSelected(timeout: Self.wait)
        let unsaved = app.buttons["savedLooks.save.o-history-casual"]
        reveal(unsaved, in: app)
        try audit("Saved Looks: All", in: app)
        let saved = app.buttons["savedLooks.scope.saved"]
        reveal(saved, in: app)
        saved.tapUntilSelected(timeout: Self.wait)
        open("savedLooks.look.o-lace-date", showing: element("lookDetail.name", in: app), in: app)
        try audit("A saved look", in: app)
        app.goBack(from: app.navigationBars.element(boundBy: 0).identifier, to: "Saved Looks", timeout: Self.wait)

        let pictures = app.buttons["savedLooks.tab.pictures"]
        reveal(pictures, in: app)
        pictures.tapUntilSelected(timeout: Self.wait)
        try audit("Pictures", in: app)
        open("savedLooks.picture.p-lace", showing: element("picture.title", in: app), in: app)
        try audit("A picture", in: app)
    }

    /// Profile, Fit and measurements, and the settings screens. Each row opens the real screen:
    /// its title, and one control only that screen has (this also stands in for a separate
    /// "every Profile row opens something" test that walked the same rows).
    @MainActor
    func testProfileAndSettings() throws {
        let app = launch(UITestLaunch.standard + ["-fixtures", "demo"])
        open("home.profile", showing: app.navigationBars["Profile"], in: app)
        try audit("Profile", in: app)
        let pushed = [
            ("profile.fit", "Fit and measurements", "fit.waist"),
            ("profile.accessibility", "Accessibility", "accessibility.openSettings"),
            ("profile.help", "Help", "help.outfits"),
            ("profile.feedback", "Send feedback", "feedback.send"),
            ("profile.privacy", "Privacy and terms", "privacy.deleteData"),
            ("profile.deleteData", "Delete my data", "deleteData.delete"),
        ]
        for (row, title, control) in pushed {
            open(row, showing: app.navigationBars[title], in: app)
            XCTAssertTrue(element(control, in: app).waitUntilExists(timeout: Self.wait), "\(title) has no \(control)")
            try audit(title, in: app)
            app.goBack(from: title, to: "Profile", timeout: Self.wait)
        }
    }

    /// Stage B screens the walks above didn't reach (Phase 35a): the try-on photo sheet and
    /// Styling access. `testBackups` and `testDeleteMyAccount` cover two more.
    @MainActor
    func testTryOnPhotoAndStylingAccess() throws {
        let app = launch(
            UITestLaunch.standard + [
                "-seed-photo-closet", "3", "-fake-signed-in", "-seed-tryon", "-cloud-tryon", "-subscription", "none",
            ])
        XCTAssertTrue(app.navigationBars["Home"].waitUntilExists(timeout: 120), "Home didn't open")
        open("home.profile", showing: app.navigationBars["Profile"], in: app)
        let done = app.buttons["tryOnPhoto.done"]
        open("profile.tryOnPhoto", showing: done, in: app)
        try audit("Your try-on photo", in: app)
        app.scrollUntilHittable(done, up: 10, down: 10)
        done.tapUntilGone(timeout: Self.wait)
        open("profile.stylingAccess", showing: app.navigationBars["Styling access"], in: app)
        try audit("Styling access", in: app)
    }

    /// Backups (Phase 21b). It's on Profile only for her own closet, so this starts with the empty
    /// closet from onboarding, as `BackupsTests` does. Then Export a copy, stuck (N11): the note
    /// and Try again, with `-fake-stuck-export` holding the export.
    @MainActor
    func testBackups() throws {
        let app = launch(
            ["-onboarding", "reset", "-tour", "off", "-fixtures", "demo", "-fake-stuck-export", "2"]
                + UITestLaunch.animationsOff + UITestLaunch.fakeBackend)
        open("welcome.getStarted", showing: app.navigationBars["Your name"], in: app)
        open("onboarding.skip", showing: app.navigationBars["Your closet stays here"], in: app)
        open("onboarding.continue", showing: app.navigationBars["How you like clothes to fit"], in: app)
        open("onboarding.skip", showing: app.navigationBars["Choose a starting closet"], in: app)
        let empty = element("onboarding.closet.empty", in: app)
        reveal(empty, in: app)
        empty.tapUntilSelected(timeout: Self.wait)
        open("onboarding.continue", showing: app.navigationBars["Home"], in: app)
        open("home.profile", showing: app.navigationBars["Profile"], in: app)
        open("profile.backups", showing: app.buttons["backups.export"], in: app)
        try audit("Backups", in: app)
        open("backups.export", showing: app.buttons["backups.exportButton"], in: app)
        open("backups.exportButton", showing: app.buttons["backups.tryAgain"], in: app)
        try audit("Export a copy: stuck", in: app)
    }

    /// Delete my account (Phase 24c), signed in with a subscription that still bills.
    @MainActor
    func testDeleteMyAccount() throws {
        let app = launch(
            UITestLaunch.standard + ["-seed-photo-closet", "3", "-fake-signed-in", "-subscription", "trial"])
        XCTAssertTrue(app.navigationBars["Home"].waitUntilExists(timeout: 120), "Home didn't open")
        open("home.privacyDrawer", showing: app.navigationBars["Privacy and terms"], in: app)
        let row = element("privacy.deleteAccount", in: app)
        reveal(row, in: app)
        row.tapUntil(app.navigationBars["Delete my account"], appears: Self.wait)
        try audit("Delete my account", in: app)
    }

    /// Privacy and terms' consent sheets and weather settings (N8): the stylist's and analytics'
    /// consents, Live weather with its city and location rows, location refused, and the city
    /// sheet empty and with a match. Nothing is allowed, and the weather choices stay in memory.
    @MainActor
    func testConsentSheetsAndWeatherSettings() throws {
        let app = launch(
            UITestLaunch.standard + [
                "-fixtures", "demo", "-cloud-stylist", "normal", "-weather-cities", "fixture", "-weather-location",
                "askDeny", "-weather-settings-memory",
            ])
        open("home.privacyDrawer", showing: app.navigationBars["Privacy and terms"], in: app)

        let stylistAllow = app.buttons["stylistConsent.allow"]
        flip("privacy.stylist.switch", until: { stylistAllow.exists }, in: app)
        try audit("Stylist consent", in: app)
        close("stylistConsent.notNow", in: app)

        let city = app.buttons["privacy.weather.city"]
        flip("privacy.weather.live", until: { city.exists }, in: app)
        let explainer = app.alerts["Use the weather where you are?"]
        reveal(app.switches["privacy.weather.location"], in: app)
        try audit("Weather settings", in: app)
        flip("privacy.weather.location", until: { explainer.exists }, in: app)
        let blocked = app.buttons["privacy.weather.openSettings"]
        explainer.buttons["Continue"].firstMatch.tapUntil(blocked, appears: Self.wait)
        reveal(blocked, in: app)
        try audit("Weather settings: location off", in: app)

        let field = element("field.weather.cityField", in: app)
        reveal(city, in: app)
        city.tapUntil(field, appears: Self.wait)
        try audit("Your city", in: app)
        let search = app.textFields.firstMatch
        search.tapUntilFocused(timeout: Self.wait)
        // Return puts the keyboard away, so the audit reads the app's sheet and not its keys.
        search.typeTextAndWait("sea\n", timeout: Self.wait)
        let match = app.buttons["weather.city.Seattle, WA"]
        XCTAssertTrue(match.waitUntilExists(timeout: Self.wait), "No match for the city")
        try audit("Your city: a match", in: app)
        reveal(match, in: app)
        match.tapUntilGone(timeout: Self.wait)

        let turnOn = app.buttons["analyticsConsent.turnOn"]
        flip("privacy.analytics.switch", until: { turnOn.exists }, in: app)
        try audit("Analytics consent", in: app)
    }

    /// Try-on's consent, then the privacy walkthrough (N8). It starts on the sample closet, whose
    /// consent is kept in memory, so every run asks. `-hold` keeps the walkthrough on its last
    /// picture and the phone's own steps waiting behind it, so nothing is made.
    @MainActor
    func testTryOnConsentAndWalkthrough() throws {
        let app = launch(
            UITestLaunch.standard + [
                "-fixtures", "demo", "-cloud-tryon", "slow", "-subscription", "active", "-hold",
                "tryon-prepare,walkthrough",
            ])
        app.tabBars.firstMatch.buttons["Saved Looks"].tapUntilSelected(timeout: Self.wait)
        open("savedLooks.look.o-weekend", showing: element("lookDetail.name", in: app), in: app)
        open("lookDetail.tryOn", showing: app.buttons["tryOn.make"], in: app)
        open("tryOn.make", showing: app.buttons["tryOnConsent.allow"], in: app)
        try audit("Try-on consent", in: app)
        open("tryOnConsent.allow", showing: element("walkthrough", in: app), in: app)
        try audit("Privacy walkthrough", in: app)
    }

    /// The try-on photo's camera and the check after it (33b, N8), on the stand-in camera, which
    /// shows a drawing and never a person. The timer is off, so the camera stays on screen.
    @MainActor
    func testTryOnCamera() throws {
        let app = launch(
            UITestLaunch.standard + ["-closet", "own", "-seed-tryon", "-cloud-tryon", "-fake-camera"])
        XCTAssertTrue(app.navigationBars["Home"].waitUntilExists(timeout: 120), "Home didn't open")
        open("home.profile", showing: app.navigationBars["Profile"], in: app)
        open("profile.tryOnPhoto", showing: app.buttons["tryOnPhoto.take"], in: app)
        let shutter = app.buttons["tryOnCapture.shutter"]
        open("tryOnPhoto.take", showing: shutter, in: app)
        let timer = app.switches["tryOnCapture.timer"]
        flip("tryOnCapture.timer", until: { (timer.value as? String) == "0" }, in: app)
        // The stand-in's hints end on "Hold still"; the picture is the same from then on.
        XCTAssertTrue(
            element("tryOnCapture.hint", in: app).waitUntilLabel(contains: "Hold still", timeout: Self.wait),
            "The camera never said she's in place")
        try audit("Try-on camera", in: app)
        shutter.tapUntil(app.buttons["tryOnPhoto.another"], appears: Self.wait)
        try audit("Try-on photo: the check", in: app)
    }

    /// Restore from a copy (21b, N8), on a copy the app makes of this closet in place of the Files
    /// picker: the passphrase, what's in the copy, and the result of Add what's missing, which
    /// changes nothing here.
    @MainActor
    func testRestore() throws {
        let app = launch(
            UITestLaunch.standard + [
                "-closet", "own", "-seed-photo-closet", "3", "-fake-picked-backup", "sample",
            ])
        XCTAssertTrue(app.navigationBars["Home"].waitUntilExists(timeout: 120), "Home didn't open")
        open("home.profile", showing: app.navigationBars["Profile"], in: app)
        open("profile.backups", showing: app.buttons["backups.restore"], in: app)
        let passphrase = app.secureTextFields["backups.unlockPassphrase"]
        open("backups.restore", showing: passphrase, in: app)
        try audit("Restore: the passphrase", in: app)
        passphrase.tapUntilFocused(timeout: Self.wait)
        // The debug copy's own passphrase (`DebugPickedBackup`). Return opens the copy.
        passphrase.typeText("debug copy passphrase\n")
        let addMissing = app.buttons["backups.addMissing"]
        XCTAssertTrue(addMissing.waitUntilExists(timeout: Self.wait), "The copy didn't open")
        try audit("Restore: what's in the copy", in: app)
        open("backups.addMissing", showing: app.buttons["backups.done"], in: app)
        try audit("Restore: done", in: app)
    }

    // MARK: Helpers

    /// Taps a switch, scrolling to it first, until `effect` holds: a sheet or an alert opens, or
    /// its value changes.
    @MainActor
    private func flip(
        _ identifier: String, until effect: @escaping @MainActor () -> Bool, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let toggle = app.switches[identifier]
        // At AX5 a row can be many screens down, further than `reveal` drags: swipe most of the way.
        for _ in 0..<12 {
            guard toggle.exists, toggle.frame.minY > app.frame.height * 1.5 else { break }
            app.swipeUp()
        }
        reveal(toggle, in: app, file: file, line: line)
        // The row's words don't flip it: tap the switch inside, or its place at the row's end. At
        // AX5 a row can be taller than the screen, so scroll to the switch itself.
        let inner = toggle.switches.firstMatch
        if inner.exists { reveal(inner, in: app, file: file, line: line) }
        let target =
            inner.exists
            ? inner.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            : toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5))
        XCTAssertTrue(
            target.tapUntil(timeout: Self.wait, effect), "\(identifier) didn't do its job", file: file, line: line)
    }

    /// Taps a sheet's button that closes it, scrolling to it first.
    @MainActor
    private func close(_ identifier: String, in app: XCUIApplication) {
        let button = app.buttons[identifier]
        reveal(button, in: app)
        button.tapUntilGone(timeout: Self.wait)
    }

    @MainActor
    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments =
            arguments + (Self.textSize.map { ["-UIPreferredContentSizeCategoryName", $0] } ?? [])
        app.launch()
        return app
    }

    /// Runs the audit on what's on screen. Each issue fails the test unless `AuditExclusions`
    /// excuses it.
    @MainActor
    private func audit(_ screen: String, in app: XCUIApplication) throws {
        // The room art and look bundles are drawn a moment after the screen appears.
        waitUntilStill()
        let exclusions = AuditExclusions(screen: screen, in: app)
        var failures: [String] = []
        try app.performAccessibilityAudit(for: .all) { issue in
            if exclusions.reason(for: issue) == nil {
                failures.append(exclusions.describe(issue))
            } else if issue.auditType == .textClipped, issue.element == nil {
                // Evidence for the exclusion: what the screen looked like when the audit said
                // its text was clipped.
                let evidence = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                evidence.name = "Excused clipped text: \(screen)"
                evidence.lifetime = .keepAlways
                self.add(evidence)
            }
            // Handled here either way: the failures are reported below with what they're about,
            // which the audit's own message ("Contrast failed") leaves out.
            return true
        }
        XCTAssertTrue(failures.isEmpty, failures.joined(separator: "\n"))
    }

    /// Waits until two screenshots a quarter of a second apart are the same, for up to five
    /// seconds: the drawings are in and nothing is moving.
    @MainActor
    private func waitUntilStill() {
        var last = Data()
        _ = waitUntilTrue(timeout: 5) {
            let now = XCUIScreen.main.screenshot().pngRepresentation
            defer { last = now }
            return now == last
        }
    }

    /// Taps a button that moves the app on, scrolling to it first, and waits for `next`.
    @MainActor
    private func open(
        _ identifier: String, showing next: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let button = app.buttons[identifier]
        reveal(button, in: app, file: file, line: line)
        button.tapUntil(next, appears: Self.wait, file: file, line: line)
    }

    @MainActor
    private func reveal(
        _ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        // A lazy grid makes a piece only once it's near the screen, so at large sizes scroll
        // down until it exists.
        if !element.waitUntilExists(timeout: 1) {
            for _ in 0..<10 where !element.exists {
                app.dragPage(up: true)
            }
        }
        XCTAssertTrue(element.waitUntilExists(timeout: Self.wait), "Missing \(element)", file: file, line: line)
        app.scrollUntilHittable(element, up: 10, down: 10)
    }

    @MainActor
    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }
}

/// The same walk at the largest text size, AX5. It audits the screens the default-size walk
/// already audits on every pull request, so it runs in the full suite only.
final class AccessibilityAuditLargeTextTests: AccessibilityAuditTests {
    override class var textSize: String? { "UICTContentSizeCategoryAccessibilityXXXL" }

    override func setUpWithError() throws {
        try skipOnPullRequests("The default-size walk audits the same screens on every pull request.")
        try super.setUpWithError()
    }
}
