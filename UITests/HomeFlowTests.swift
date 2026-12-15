import XCTest

final class HomeFlowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-welcomed", "YES", "-dontSave", "YES"]
        app.launch()
    }

    private func openAction(_ title: String) {
        let button = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", title)).firstMatch
        tapVisible(button, title)
    }

    private func tapVisible(_ button: XCUIElement, _ title: String) {
        for _ in 0..<3 {
            if button.waitForExistence(timeout: 5) && button.isHittable {
                button.tap()
                return
            }
            app.swipeUp()
        }
        XCTAssertTrue(button.isHittable, title)
        button.tap()
    }

    private func openHistory() {
        app.tabBars.buttons["Settings"].tap()
        openAction("Activity history")
        XCTAssertTrue(app.navigationBars["Activity history"].waitForExistence(timeout: 5))
    }

    private func backToSettings() {
        app.navigationBars["Activity history"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    }

    func testEditingLinkRemovesPreviousResult() {
        openAction("Check a link")
        let field = app.descendants(matching: .any)["checkerInput"].firstMatch
        field.tap()
        field.typeText("https://example.org")
        XCTAssertTrue(app.buttons["Check locally"].isEnabled, app.debugDescription)
        app.buttons["Check locally"].tap()
        let destination = app.staticTexts["resultDomain"]
        XCTAssertTrue(destination.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(destination.label, "example.org")
        field.tap()
        field.typeText("a")
        XCTAssertFalse(destination.exists)
    }

    func testMessageCheckerKeepsMessagesOutOfEnabledActivity() {
        app.tabBars.buttons["Settings"].tap()
        setActivitySavingDisabled(false)
        app.tabBars.buttons["Tools"].tap()
        openAction("Message Checker")
        let input = app.descendants(matching: .any)["messageInput"].firstMatch
        input.tap()
        input.typeText("Urgent: send gift cards")
        app.buttons["Check message"].tap()
        XCTAssertTrue(app.staticTexts["Possible scam"].waitForExistence(timeout: 5))
        openHistory()
        XCTAssertTrue(app.staticTexts["No checks saved yet"].waitForExistence(timeout: 5))
        backToSettings()
        setActivitySavingDisabled(true)
    }

    func testManualQRAndPrivateActivity() {
        openAction("Scan a QR code")
        app.buttons["Scan with camera"].tap()
        let manual = app.buttons["Enter QR contents"]
        XCTAssertTrue(manual.waitForExistence(timeout: 6))
        manual.tap()
        let field = app.descendants(matching: .any)["checkerInput"].firstMatch
        field.tap()
        field.typeText("hello")
        XCTAssertTrue(app.buttons["Check locally"].isEnabled, app.debugDescription)
        app.buttons["Check locally"].tap()
        XCTAssertTrue(app.staticTexts["Unverified content"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(app.staticTexts["qrTextPreview"].label, "hello")
        openHistory()
        XCTAssertTrue(app.staticTexts["Activity saving is off"].waitForExistence(timeout: 5))
    }

    func testPrivacyChecklistReview() {
        app.tabBars.buttons["Protection"].tap()
        XCTAssertTrue(app.navigationBars["Protection"].waitForExistence(timeout: 10))
        tapVisible(app.buttons["privacyChecksLink"].firstMatch, "Privacy Checks")
        XCTAssertTrue(app.navigationBars["Privacy Checks"].waitForExistence(timeout: 10))
        openAction("Cross-site tracking")
        let mark = app.buttons["Mark as reviewed"]
        XCTAssertTrue(mark.waitForExistence(timeout: 5))
        mark.tap()
        let undo = app.buttons["Undo review"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.tap()
        XCTAssertTrue(mark.exists)
    }

    func testDeviceAndNetworkReturnToProtection() {
        app.tabBars.buttons["Protection"].tap()
        for screen in ["Device Security", "Network Check"] {
            XCTAssertTrue(app.navigationBars["Protection"].waitForExistence(timeout: 5))
            openAction(screen)
            let bar = app.navigationBars[screen]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            bar.buttons.element(boundBy: 0).tap()
        }
        XCTAssertTrue(app.navigationBars["Protection"].waitForExistence(timeout: 5))
    }

    func testOptingOutClearsSavedActivityAcrossLaunches() {
        app.tabBars.buttons["Settings"].tap()
        setActivitySavingDisabled(false)
        app.tabBars.buttons["Home"].tap()
        openAction("Check a link")
        let field = app.descendants(matching: .any)["checkerInput"].firstMatch
        field.tap()
        field.typeText("https://example.org")
        app.buttons["Check locally"].tap()
        openHistory()
        let saved = app.descendants(matching: .any)["activitySummary"].firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(saved.label, "Link check: No local warning found")

        app.terminate()
        app.launchArguments = ["-welcomed", "YES"]
        app.launch()
        openHistory()
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        backToSettings()
        setActivitySavingDisabled(true)
        app.terminate()
        app.launch()
        openHistory()
        XCTAssertTrue(app.staticTexts["Activity saving is off"].waitForExistence(timeout: 5))
        backToSettings()
        setActivitySavingDisabled(false)
        openHistory()
        XCTAssertTrue(app.staticTexts["No checks saved yet"].waitForExistence(timeout: 5))
        backToSettings()
        setActivitySavingDisabled(true)
    }

    private func setActivitySavingDisabled(_ disabled: Bool) {
        let toggle = app.switches["Don't Save Activity"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        let expected = disabled ? "1" : "0"
        if toggle.value as? String != expected {
            let control = toggle.switches.firstMatch
            let target = control.exists ? control : toggle
            XCTAssertTrue(target.isHittable)
            target.tap()
            let changed = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == %@", expected), object: toggle
            )
            XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 8), .completed)
        }
        XCTAssertEqual(toggle.value as? String, expected)
        let detail = disabled ? "Saving is off" : "Saved on this device"
        let history = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", detail)).firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: 5))
    }

    func testProtectionAndSettingsNavigation() {
        app.tabBars.buttons["Protection"].tap()
        for (name, destination) in [("Call Protection", "Call Protection"), ("Message Filter", "Message Filter"), ("Web Protection", "Web Protection")] {
            openAction(name)
            XCTAssertTrue(app.navigationBars[destination].waitForExistence(timeout: 5))
            if name == "Call Protection" { XCTAssertTrue(app.buttons["Open call blocking settings"].exists) }
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.switches["Don't Save Activity"].exists)
    }

    func testProtectionReviewOpensEachCheck() {
        XCTAssertTrue(app.staticTexts["Kabuto Mobile Security"].waitForExistence(timeout: 5))
        openAction("Review Protection")
        for screen in ["Call Protection", "Device Security", "Message Filter", "Web Protection"] {
            openAction(screen)
            let bar = app.navigationBars[screen]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            bar.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.navigationBars["Review Protection"].waitForExistence(timeout: 5))
        }
    }

    func testGuidedMessageReviewUpdatesHomeAndCanBeUndone() {
        openAction("Review Protection")
        openAction("Message Filter")
        openAction("Mark as reviewed")
        let review = app.navigationBars["Review Protection"]
        XCTAssertTrue(review.waitForExistence(timeout: 5))
        review.buttons.element(boundBy: 0).tap()
        let detail = app.staticTexts["reviewDetail"]
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        XCTAssertFalse(detail.label.contains("Message Filter"))
        XCTAssertTrue(detail.label.contains("Web Protection"))
        app.tabBars.buttons["Protection"].tap()
        openAction("Message Filter")
        openAction("Undo review")
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        XCTAssertTrue(detail.label.contains("Message Filter"))
    }

    func testChangingWebProviderClearsManualReview() {
        app.tabBars.buttons["Protection"].tap()
        openAction("Web Protection")
        app.buttons["System Default"].tap()
        openAction("Mark as reviewed")
        openAction("Web Protection")
        let undo = app.buttons["Undo review"]
        for _ in 0..<3 {
            if undo.waitForExistence(timeout: 2) && undo.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(undo.isHittable)
        if !app.buttons["Quad9 Secure"].isHittable { app.swipeDown() }
        app.buttons["Quad9 Secure"].tap()
        openAction("Mark as reviewed")
        XCTAssertTrue(app.navigationBars["Protection"].waitForExistence(timeout: 5))
    }

    func testToolsOpensEachChecker() {
        app.tabBars.buttons["Tools"].tap()
        for (name, screen) in [("Link Checker", "Link Checker"), ("Message Checker", "Check a message"), ("QR Safety Scanner", "QR Safety Scanner")] {
            openAction(name)
            let bar = app.navigationBars[screen]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            bar.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.navigationBars["Tools"].waitForExistence(timeout: 5))
        }
    }

    func testMessageCheckExplainsTheWarning() {
        openAction("Check a link or message")
        app.segmentedControls.buttons["Message"].tap()
        let input = app.descendants(matching: .any)["messageInput"].firstMatch
        input.tap()
        input.typeText("Urgent: send a gift card")
        app.buttons["Check message"].tap()
        XCTAssertTrue(app.staticTexts["Possible scam"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "gift card")).count > 0)
    }

    func testSwitchingCheckModesPreservesDraftsAndResults() {
        openAction("Check a link or message")
        let url = "https://example.org"
        let link = app.descendants(matching: .any)["checkerInput"].firstMatch
        link.tap()
        link.typeText(url)
        app.buttons["Check locally"].tap()
        let modes = app.segmentedControls.buttons
        modes["Message"].tap()
        let message = app.descendants(matching: .any)["messageInput"].firstMatch
        let sample = "Urgent: send a gift card"
        message.tap()
        message.typeText(sample)
        app.buttons["Check message"].tap()

        modes["Link"].tap()
        XCTAssertEqual(link.value as? String, url)
        XCTAssertEqual(app.staticTexts["resultDomain"].label, "example.org")
        modes["Message"].tap()
        XCTAssertEqual(message.value as? String, sample)
        XCTAssertTrue(app.staticTexts["Possible scam"].exists)
        message.tap()
        message.typeText(".")
        XCTAssertFalse(app.staticTexts["Possible scam"].exists)
    }

    func testProvidersAreVisibleAndSelectable() {
        app.tabBars.buttons["Protection"].tap()
        openAction("Web Protection")
        for provider in ["Quad9 Secure", "Cloudflare Malware Blocking", "Cloudflare 1.1.1.1", "Google Public DNS", "System Default", "Custom DNS"] {
            XCTAssertTrue(app.buttons[provider].exists, provider)
        }
        app.buttons["Google Public DNS"].tap()
        XCTAssertTrue(app.buttons["Google Public DNS"].isSelected)
    }

    func testWebProtectionKeepsInstallationGuidanceAfterCreatingProfile() {
        app.terminate()
        app.launchArguments += ["-dnsChoice", "Quad9 Secure"]
        app.launch()
        app.tabBars.buttons["Protection"].tap()
        openAction("Web Protection")
        app.buttons["Create setup profile"].tap()
        XCTAssertTrue(app.staticTexts["Profile created"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Export setup profile"].exists)
        let installStep = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "tap Profile Downloaded")).firstMatch
        for _ in 0..<4 {
            if installStep.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(installStep.isHittable, app.debugDescription)
    }

    func testCustomDNSRejectsAnOutOfRangePort() {
        app.terminate()
        app.launchArguments += ["-dnsChoice", "Custom DNS", "-dnsCustom", ""]
        app.launch()
        app.tabBars.buttons["Protection"].tap()
        openAction("Web Protection")
        let address = app.textFields["customDNSInput"]
        for _ in 0..<3 {
            if address.isHittable { break }
            app.swipeUp()
        }
        address.tap()
        address.typeText("https://example.org:65536/dns-query")
        XCTAssertEqual(address.value as? String, "https://example.org:65536/dns-query")
        address.typeText("\n")
        let create = app.buttons["Create setup profile"]
        for _ in 0..<3 {
            if create.isHittable { break }
            app.swipeUp()
        }
        create.tap()
        let alert = app.alerts["Kabuto"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "valid HTTPS DNS address")).firstMatch.exists)
        alert.buttons["OK"].tap()
        XCTAssertFalse(app.buttons["Export setup profile"].exists)
        let review = app.buttons["Mark as reviewed"]
        for _ in 0..<4 {
            if review.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(review.exists)
        XCTAssertFalse(review.isEnabled)
    }

    func testHomeWithLargeText() throws {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        try app.performAccessibilityAudit(for: [.textClipped, .contrast])
        let scan = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Scan a QR code")).firstMatch
        for _ in 0..<5 {
            if scan.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(scan.isHittable)
        scan.tap()
        XCTAssertTrue(app.navigationBars["QR Safety Scanner"].waitForExistence(timeout: 5))
    }
}
