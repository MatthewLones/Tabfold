import XCTest

@MainActor
final class Flow: XCTestCase {
  func capture(_ name: String) {
    let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    image.name = name
    image.lifetime = .keepAlways
    add(image)
  }

  func testDockAndReimbursements() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-uiTesting", "-debtDemo"]
    app.launch()
    let groups = app.buttons["tab.groups"]
    XCTAssertTrue(groups.waitForExistence(timeout: 20))
    XCTAssertTrue(groups.isSelected)
    XCTAssertFalse(app.buttons["tab.balances"].exists)
    for tab in ["tab.history", "tab.profile"] {
      let button = app.buttons[tab]
      let point = button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.86))
      point.press(
        forDuration: 0.03, thenDragTo: point.withOffset(CGVector(dx: 0, dy: -200)),
        withVelocity: .fast, thenHoldForDuration: 0)
      XCTAssertTrue(groups.isSelected)
      button.swipeUp()
      XCTAssertTrue(groups.isSelected, "Upward swipe changed the selected tab")
    }
    app.buttons["tab.profile"].tap()
    XCTAssertTrue(app.buttons["tab.profile"].isSelected)
    groups.tap()
    app.buttons["group.Lisbon"].tap()
    app.buttons["Balances"].firstMatch.tap()
    XCTAssertTrue(app.buttons["myReimbursements"].waitForExistence(timeout: 5))
    app.buttons["myReimbursements"].tap()
    XCTAssertTrue(app.staticTexts["Others"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons.matching(identifier: "Mark as paid").count > 1)
    capture("Reimbursements")
    XCUIDevice.shared.press(.home)
    XCTAssertTrue(
      app.wait(for: .runningBackground, timeout: 6) || app.state == .runningBackgroundSuspended)
    app.activate()
    XCTAssertTrue(app.buttons["closeReimbursements"].waitForExistence(timeout: 7))
    app.buttons["closeReimbursements"].tap()
    XCTAssertTrue(app.buttons["reimbursements"].waitForExistence(timeout: 5))
    app.buttons["reimbursements"].tap()
    XCTAssertTrue(app.staticTexts["Others"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Share with your friends"].exists)
  }

  func testExpenseAndSettlement() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-uiTesting"]
    app.launch()
    let lisbon = app.buttons["group.Lisbon"]
    XCTAssertTrue(lisbon.waitForExistence(timeout: 20))
    XCTAssertTrue(lisbon.label.contains("CAD"))
    XCTAssertFalse(app.buttons["tab.settings"].exists)
    capture("Groups")
    lisbon.tap()
    let add = app.buttons["addExpense"]
    XCTAssertTrue(add.waitForExistence(timeout: 15))
    capture("Expenses")
    app.buttons["Balances"].firstMatch.tap()
    XCTAssertTrue(app.buttons["reimbursements"].waitForExistence(timeout: 6))
    capture("Balances")
    app.buttons["Photos"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Add photo"].waitForExistence(timeout: 6))
    capture("Photos")
    app.buttons["Expenses"].firstMatch.tap()
    add.tap()
    let price = app.textFields["amount"]
    XCTAssertTrue(price.waitForExistence(timeout: 5))
    capture("AddForm")
    price.tap()
    price.typeText("40")
    let purpose = app.textFields["description"]
    purpose.tap()
    purpose.typeText("Museum tickets")
    app.buttons["Save expense"].tap()
    let ticket = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Museum tickets'"))
      .firstMatch
    XCTAssertTrue(ticket.waitForExistence(timeout: 6))
    app.buttons["Balances"].firstMatch.tap()
    app.buttons["reimbursements"].tap()
    let pay = app.buttons["Mark as paid"].firstMatch
    XCTAssertTrue(pay.waitForExistence(timeout: 4))
    pay.tap()
    app.alerts.buttons["Record payment"].tap()
    XCTAssertTrue(app.buttons["closeReimbursements"].waitForNonExistence(timeout: 5))
    XCTAssertTrue(app.buttons["reimbursements"].waitForExistence(timeout: 5))
    app.buttons["Expenses"].firstMatch.tap()
    let record = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Reimbursement'"))
      .firstMatch
    XCTAssertTrue(record.waitForExistence(timeout: 6))
    app.navigationBars.buttons.element(boundBy: 0).tap()
    XCTAssertTrue(lisbon.waitForExistence(timeout: 5))
    app.buttons["tab.history"].tap()
    XCTAssertTrue(app.textFields["Find a bill or payer"].waitForExistence(timeout: 4))
    capture("History")
    XCTAssertTrue(app.buttons["event.1"].waitForExistence(timeout: 5))
    app.buttons["reverseHistory"].tap()
    XCTAssertTrue(app.buttons["event.7"].waitForExistence(timeout: 5))
    XCTAssertTrue(ticket.exists)
    XCTAssertTrue(record.exists)
    app.buttons["event.7"].tap()
    XCTAssertTrue(app.staticTexts["Reimbursement #7"].waitForExistence(timeout: 5))
    capture("Record")
    app.buttons["Close"].tap()
    app.buttons["openHistoryGroup"].tap()
    XCTAssertTrue(add.waitForExistence(timeout: 5))
  }

  func testIncomeAndTransfer() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-uiTesting"]
    app.launch()
    XCTAssertTrue(app.buttons["group.Lisbon"].waitForExistence(timeout: 18))
    app.buttons["group.Lisbon"].tap()
    for mode in ["Income", "Transfer"] {
      let add = app.buttons["addExpense"]
      XCTAssertTrue(add.waitForExistence(timeout: 6))
      add.tap()
      app.buttons[mode].firstMatch.tap()
      capture(mode)
      let purpose = app.textFields["description"]
      purpose.tap()
      purpose.typeText(mode == "Income" ? "Hotel refund" : "Cash payment")
      let amount = app.textFields["amount"]
      amount.tap()
      amount.typeText("8")
      app.buttons["Save " + mode.lowercased()].tap()
      let item = app.buttons.containing(
        NSPredicate(format: "label CONTAINS %@", mode == "Income" ? "Hotel refund" : "Cash payment")
      ).firstMatch
      XCTAssertTrue(item.waitForExistence(timeout: 8))
    }
  }

  func testExport() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-uiTesting"]
    app.launch()
    XCTAssertTrue(app.buttons["group.Lisbon"].waitForExistence(timeout: 15))
    app.buttons["tab.history"].tap()
    XCTAssertTrue(app.buttons["Export history"].waitForExistence(timeout: 5))
    app.buttons["Export history"].tap()
    XCTAssertTrue(app.buttons["Export CSV"].waitForExistence(timeout: 5))
    capture("Export")
    app.buttons["Export CSV"].tap()
    XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 14))
    capture("Picker")
  }

  func testSharedInvitations() throws {
    continueAfterFailure = false
    guard let code = ProcessInfo.processInfo.environment["TABFOLD_TEST_INVITE"],
      code.hasPrefix("http://127.0.0.1:")
    else { throw XCTSkip("Needs a local test server with a single-person owner invitation.") }
    let app = XCUIApplication()
    app.launchArguments = ["-uiTesting"]
    app.launchEnvironment["TABFOLD_TEST_INVITE"] = code
    app.launch()
    XCTAssertTrue(app.buttons["Add person"].waitForExistence(timeout: 18))
    app.buttons["Add person"].tap()
    let name = app.textFields["newMember"]
    XCTAssertTrue(name.waitForExistence(timeout: 6))
    name.tap()
    name.typeText("Jamie")
    app.buttons["Add person"].firstMatch.tap()
    let invite = app.buttons["invite.Jamie"]
    XCTAssertTrue(invite.waitForExistence(timeout: 8))
    invite.tap()
    XCTAssertTrue(app.alerts.buttons["Create invitation"].waitForExistence(timeout: 6))
    app.alerts.buttons["Create invitation"].tap()
    XCTAssertTrue(app.staticTexts["Invitation ready for Jamie"].waitForExistence(timeout: 8))
  }

  func testSoloGroup() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-uiTesting"]
    app.launch()
    XCTAssertTrue(app.buttons["New group"].waitForExistence(timeout: 15))
    app.buttons["New group"].tap()
    let title = app.textFields["Group name"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    title.tap()
    title.typeText("House")
    let me = app.textFields["Your name"]
    me.tap()
    me.typeText("Matt")
    let create = app.buttons["Create group"]
    if !create.isHittable { app.swipeUp() }
    create.tap()
    XCTAssertTrue(app.staticTexts["groupTitle"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Add person"].exists)
    app.buttons["addExpense"].tap()
    XCTAssertTrue(app.buttons["Expense"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["Transfer"].exists)
  }

  func testNewGroup() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-uiTesting"]
    app.launch()
    let groups = app.buttons["group.Lisbon"]
    XCTAssertTrue(groups.waitForExistence(timeout: 12))

    let create = app.buttons["New group"]
    XCTAssertTrue(create.waitForExistence(timeout: 5))
    create.tap()
    let name = app.textFields["Group name"]
    XCTAssertTrue(name.waitForExistence(timeout: 4))
    name.tap()
    name.typeText("Cabin")
    let me = app.textFields["Your name"]
    me.tap()
    me.typeText("Sam")
    let friends = app.descendants(matching: .any)["friends"]
    friends.tap()
    friends.typeText("Alex, Mia")
    let save = app.buttons["Create group"]
    if !save.isHittable { app.swipeUp() }
    save.tap()
    let current = app.staticTexts["groupTitle"]
    XCTAssertTrue(current.waitForExistence(timeout: 4))
    XCTAssertTrue(current.label.contains("Cabin"))
    app.navigationBars.buttons.element(boundBy: 0).tap()
    XCTAssertTrue(app.buttons["group.Cabin"].waitForExistence(timeout: 6))
    XCTAssertTrue(app.buttons["group.Cabin"].label.contains("CAD"))
    app.buttons["tab.history"].tap()
    XCTAssertTrue(app.buttons["openHistoryGroup"].waitForExistence(timeout: 6))
    XCTAssertTrue(app.buttons["openHistoryGroup"].label.contains("Cabin"))
    XCTAssertFalse(
      app.buttons.containing(NSPredicate(format: "label CONTAINS 'Coffee'")).firstMatch.exists)
    app.buttons["tab.groups"].tap()
    app.buttons["group.Lisbon"].tap()
    XCTAssertTrue(current.waitForExistence(timeout: 5))
    XCTAssertTrue(current.label.contains("Lisbon"))
  }

  func testWelcomeFirstGroup() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-uiTesting", "-previewWelcome", "-emptyWelcome"]
    app.launch()
    let next = app.buttons["welcome.next"]
    XCTAssertTrue(next.waitForExistence(timeout: 18))
    XCTAssertTrue(app.buttons["welcome.join"].exists)
    next.tap()
    next.tap()
    next.tap()
    XCTAssertTrue(app.staticTexts["New group"].waitForExistence(timeout: 6))
    app.terminate()
    app.launch()
    XCTAssertTrue(next.waitForExistence(timeout: 18))
    app.buttons["welcome.join"].tap()
    XCTAssertTrue(app.staticTexts["Join a group"].waitForExistence(timeout: 6))
  }

  func testWelcomeReplay() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-uiTesting", "-previewWelcome"]
    app.launch()
    let next = app.buttons["welcome.next"]
    XCTAssertTrue(next.waitForExistence(timeout: 18))
    capture("Welcome")
    next.tap()
    let toggle = app.buttons["practice.Mia"]
    XCTAssertTrue(toggle.waitForExistence(timeout: 5))
    toggle.tap()
    XCTAssertEqual(app.staticTexts["practice.owed"].label, "$24.00")
    XCTAssertEqual(toggle.value as? String, "Excluded")
    Thread.sleep(forTimeInterval: 0.45) // Wait for the selection animation before the screenshot.
    capture("Practice")
    next.tap()
    XCTAssertTrue(app.staticTexts["$21.00"].waitForExistence(timeout: 5))
    capture("Correction")
    next.tap()
    XCTAssertTrue(app.buttons["group.Lisbon"].waitForExistence(timeout: 5))
    app.buttons["group.Lisbon"].tap()
    app.buttons["addExpense"].tap()
    let price = app.textFields["amount"]
    price.tap()
    price.typeText("37")
    XCUIDevice.shared.press(.home)
    XCTAssertTrue(app.wait(for: .runningBackground, timeout: 6) || app.state == .runningBackgroundSuspended)
    app.activate()
    XCTAssertTrue(app.buttons["welcome.skip"].waitForExistence(timeout: 8))
    app.buttons["welcome.skip"].tap()
    XCTAssertTrue(price.waitForExistence(timeout: 4))
    XCTAssertTrue((price.value as? String)?.contains("37") == true)
  }
}
