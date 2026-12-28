import XCTest

@MainActor
final class Flow: XCTestCase {
  func capture(_ name: String) {
    let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    image.name = name
    image.lifetime = .keepAlways
    add(image)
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
    XCTAssertTrue(app.buttons["Settle up"].waitForExistence(timeout: 6))
    capture("Balances")
    app.buttons["Photos"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Add photo"].waitForExistence(timeout: 6))
    app.buttons["Expenses"].firstMatch.tap()
    add.tap()
    let price = app.textFields["amount"]
    XCTAssertTrue(price.waitForExistence(timeout: 5))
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
    app.buttons["Settle up"].tap()
    let pay = app.buttons.containing(NSPredicate(format: "label CONTAINS '→'")).firstMatch
    XCTAssertTrue(pay.waitForExistence(timeout: 4))
    pay.tap()
    app.alerts.buttons["Record payment"].tap()
    app.buttons["Expenses"].firstMatch.tap()
    let record = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Settlement'"))
      .firstMatch
    XCTAssertTrue(record.waitForExistence(timeout: 6))
    app.navigationBars.buttons.element(boundBy: 0).tap()
    XCTAssertTrue(lisbon.waitForExistence(timeout: 5))
    app.buttons["tab.history"].tap()
    XCTAssertTrue(app.textFields["Find a bill or payer"].waitForExistence(timeout: 4))
    XCTAssertTrue(ticket.exists)
    XCTAssertTrue(record.exists)
    app.buttons["openHistoryGroup"].tap()
    XCTAssertTrue(add.waitForExistence(timeout: 5))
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
}
