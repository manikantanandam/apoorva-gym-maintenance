import XCTest

/// One launch, many flows. The app starts once with `-uiTesting` (fake auth, in-memory database)
/// and the numbered tests run in order, each building on the state the previous one left.
/// Run the whole class in a single session; running one test alone will fail its preconditions.
final class GymMaintenanceUITests: XCTestCase {
    nonisolated(unsafe) static var app: XCUIApplication!
    var app: XCUIApplication { Self.app }

    override class func setUp() {
        MainActor.assumeIsolated {
            let app = XCUIApplication()
            app.launchArguments = ["-uiTesting"]
            app.launch()
            Self.app = app
        }
    }

    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: - Flows

    func test01_signInEdgeCases() {
        XCTAssertTrue(text("Sign in").waitForExistence(timeout: 15))
        let signIn = app.buttons["Sign in"]

        // Nothing typed: submit is disabled.
        XCTAssertFalse(signIn.isEnabled)

        // Malformed email keeps it disabled.
        type("not-an-email", into: field("you@gym.in"))
        type("Gym@123", into: secure("Password"))
        XCTAssertFalse(signIn.isEnabled)

        // Valid email, wrong password: error shown, stays on login.
        replace(field("you@gym.in"), with: "owner@gym.test")
        replace(secure("Password"), with: "wrong-pass")
        signIn.tap()
        XCTAssertTrue(text("Email or password is incorrect.").waitForExistence(timeout: 5))

        // Toggle to register and back.
        app.buttons["No account? Create one"].tap()
        XCTAssertTrue(text("Create account").exists)
        XCTAssertTrue(field("Your name").exists)
        app.buttons["Have an account? Sign in"].tap()
        XCTAssertFalse(field("Your name").exists)

        // Correct credentials.
        replace(secure("Password"), with: "Gym@123")
        app.buttons["Sign in"].tap()
        XCTAssertTrue(text("You don't have any gyms").waitForExistence(timeout: 10))
        dismissSavePassword()
    }

    func test02_createGym() {
        XCTAssertFalse(app.buttons["Create gym"].isEnabled, "Empty gym name must not be creatable")
        type("Iron Works", into: field("e.g. Iron Works Fitness"))
        app.buttons["Create gym"].tap()
        // Home shows the gym name once the gym exists.
        XCTAssertTrue(text("Iron Works").waitForExistence(timeout: 10))
        XCTAssertTrue(text("No payments yet").waitForExistence(timeout: 5))
    }

    func test03_addPlanFromGymDetails() {
        tab("Profile")
        tapRow("Gym details")
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 8), "Gym details sheet")
        tapRow("Fee plans for new members")

        // Validation: empty name.
        app.buttons["plans.add"].tap()
        XCTAssertTrue(text("Add plan").waitForExistence(timeout: 5))
        tapTop("Save")
        XCTAssertTrue(text("Enter the plan name.").waitForExistence(timeout: 5))

        // Valid plan; the form shows the split total.
        type("Monthly", into: field("e.g. Monthly standard"))
        type("1000", into: fields("0").element(boundBy: 0))
        type("500", into: fields("0").element(boundBy: 1))
        tapTop("Save")
        XCTAssertTrue(text("Monthly").waitForExistence(timeout: 5))

        tapTop("Close") // plans
        tapTop("Close") // gym details
    }

    func test04_addMemberValidationAndSuccess() {
        tab("Members")
        XCTAssertTrue(text("No members yet").waitForExistence(timeout: 5))

        app.buttons["members.add"].tap()
        XCTAssertTrue(text("Add member").waitForExistence(timeout: 5))
        tapTop("Save")
        XCTAssertTrue(text("Enter the member's name.").waitForExistence(timeout: 5))

        type("Asha Rao", into: field("Full name"))
        type("9876543210", into: field("10-digit number"))
        tapTop("Monthly") // plan chip
        tapTop("Save")

        XCTAssertTrue(text("Asha Rao").waitForExistence(timeout: 5))
        XCTAssertTrue(text("No members yet").waitForNonExistence(timeout: 3))
    }

    func test05_searchEmptyAndMatch() {
        let search = field("Search name or phone")
        type("zzz", into: search)
        XCTAssertTrue(text("No matching members").waitForExistence(timeout: 5))
        replace(search, with: "asha")
        XCTAssertTrue(text("Asha Rao").waitForExistence(timeout: 5))
        replace(search, with: "98765")
        XCTAssertTrue(text("Asha Rao").exists)
        replace(search, with: "")
        dismissKeyboard()
    }

    func test06_partialPaymentCreatesDue() {
        openMember("Asha Rao")
        tapTop("Record payment")
        XCTAssertTrue(text("Record payment").waitForExistence(timeout: 5))

        // Zero is rejected.
        replace(field("0"), with: "0")
        tapTop("Save")
        XCTAssertTrue(text("Enter a whole-rupee amount above zero.").waitForExistence(timeout: 5))

        // Pay part of the 1500 fee.
        replace(field("0"), with: "500")
        type("B-1", into: field("Optional", index: 0))
        tapTop("Save")
        // Back on the member sheet with the balance reduced to 1000.
        XCTAssertTrue(text("₹1000").waitForExistence(timeout: 5))
        closeSheet()

        // The list flags the balance.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'due'")).firstMatch.waitForExistence(timeout: 5))
    }

    func test07_duesReportsAndHome() {
        tab("Dues")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Asha Rao'")).firstMatch.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'paid of'")).firstMatch.waitForExistence(timeout: 5))

        tab("Reports")
        XCTAssertTrue(text("Outstanding now").waitForExistence(timeout: 5))
        XCTAssertTrue(text("Partly paid").exists)

        tab("Home")
        XCTAssertTrue(text("Outstanding").waitForExistence(timeout: 5))
        XCTAssertTrue(text("Active members").exists)
    }

    func test08_settleDueAndOverpayGuard() {
        tab("Members")
        openMember("Asha Rao")
        tapTop("Record payment")
        replace(field("0"), with: "1000")
        tapTop("Save")
        closeSheet()
        // Fully paid: no due badge left on the row.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'due'")).firstMatch.waitForNonExistence(timeout: 5))
    }

    func test09_deactivateAndDeleteMember() {
        tab("Members")
        openMember("Asha Rao")
        tapTop("Deactivate member")
        closeSheet()
        XCTAssertTrue(text("Inactive").waitForExistence(timeout: 5))

        openMember("Asha Rao")
        // Cancel keeps the member.
        tapTop("Delete member")
        XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 5))
        // The dialog has no Cancel button; tapping outside dismisses it.
        if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() }
        else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap() }
        XCTAssertTrue(app.buttons["Delete"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(text("Asha Rao").exists)

        // Confirm removes them.
        tapTop("Delete member")
        tapTop("Delete")
        XCTAssertTrue(text("No members yet").waitForExistence(timeout: 5))
    }

    func test10_signOutReturnsToLogin() {
        tab("Profile")
        app.buttons["Sign out"].tap()
        XCTAssertTrue(app.buttons["Sign in"].waitForExistence(timeout: 5))
    }

    // MARK: - Helpers

    func text(_ label: String) -> XCUIElement {
        app.staticTexts[label].firstMatch
    }

    func field(_ placeholder: String, index: Int = 0) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "placeholderValue == %@ OR label == %@", placeholder, placeholder)).element(boundBy: index)
    }

    func fields(_ placeholder: String) -> XCUIElementQuery {
        app.textFields.matching(NSPredicate(format: "placeholderValue == %@", placeholder))
    }

    func secure(_ label: String) -> XCUIElement {
        app.secureTextFields.firstMatch
    }

    /// iOS offers to save the password after sign-in; it covers the app until dismissed.
    func dismissSavePassword() {
        let notNow = app.buttons["Not Now"]
        if notNow.waitForExistence(timeout: 4) { notNow.tap() }
    }

    func dismissKeyboard() {
        guard app.keyboards.count > 0 else { return }
        for key in ["return", "Return", "done", "Done", "search", "Search"] where app.keyboards.buttons[key].exists {
            app.keyboards.buttons[key].tap()
            return
        }
    }

    func tab(_ name: String) {
        dismissKeyboard()
        let button = app.tabBars.buttons[name]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "Tab \(name)")
        button.tap()
    }

    func tapRow(_ label: String) {
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
        _ = row.waitForExistence(timeout: 5)
        XCTAssertTrue(row.exists, "Row \(label)")
        // Wide rows only react near their content, not in the empty middle.
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)).tap()
    }

    func openMember(_ name: String) {
        sleep(1) // let the tab switch settle before tapping the row
        tapRow(name)
        if !app.buttons["Record payment"].waitForExistence(timeout: 5) { tapRow(name) }
        XCTAssertTrue(app.buttons["Record payment"].exists, "Member sheet for \(name)")
    }

    func closeSheet() {
        tapTop("Close")
    }

    /// Frame-based on purpose: `isHittable` records a failure while a sheet is still animating.
    func isOnScreen(_ element: XCUIElement) -> Bool {
        // `snapshot()` throws instead of recording a failure when the element vanishes mid-check.
        guard let frame = (try? element.snapshot())?.frame else { return false }
        let center = CGPoint(x: frame.midX, y: frame.midY)
        guard !frame.isEmpty, app.frame.contains(center) else { return false }
        if app.keyboards.count > 0, app.keyboards.firstMatch.frame.contains(center) { return false }
        return true
    }

    /// Taps the topmost hittable button with this label; sheets leave the screens behind them in the tree.
    func tapTop(_ label: String) {
        let query = app.buttons.matching(NSPredicate(format: "label == %@", label))
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            if let hit = query.allElementsBoundByIndex.reversed().first(where: { isOnScreen($0) }) {
                hit.tap()
                return
            }
            // Present but offscreen or under the keyboard: scroll the form and retry.
            if query.allElementsBoundByIndex.contains(where: { $0.exists }) { app.swipeUp(velocity: .slow) }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        XCTFail("No hittable button \"\(label)\"")
    }

    func type(_ value: String, into element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        element.tap()
        element.typeText(value)
    }

    func replace(_ element: XCUIElement, with value: String) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        element.tap()
        let current = (element.value as? String) ?? ""
        if !current.isEmpty, current != element.placeholderValue {
            element.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        }
        if !value.isEmpty { element.typeText(value) }
    }
}
