import XCTest

@MainActor
final class Flow: XCTestCase {
  func testExpenseAndSettlement() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-uiTesting"]
    app.launch()
    let add = app.buttons["addExpense"]
    XCTAssertTrue(add.waitForExistence(timeout: 15))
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
    app.buttons["Settle up"].tap()
    let pay = app.buttons.containing(NSPredicate(format: "label CONTAINS '→'")).firstMatch
    XCTAssertTrue(pay.waitForExistence(timeout: 4))
    pay.tap()
    app.alerts.buttons["Record payment"].tap()
    let record = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Settlement'"))
      .firstMatch
    XCTAssertTrue(record.waitForExistence(timeout: 6))
    app.buttons["tab.history"].tap()
    XCTAssertTrue(app.textFields["Find a bill or payer"].waitForExistence(timeout: 4))
    XCTAssertTrue(ticket.exists)
    XCTAssertTrue(record.exists)
  }

  func testNewGroup() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-uiTesting"]
    app.launch()
    let groups = app.buttons["tab.groups"]
    XCTAssertTrue(groups.waitForExistence(timeout: 12))
    groups.tap()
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
    let current = app.buttons["currentGroup"]
    XCTAssertTrue(current.waitForExistence(timeout: 4))
    XCTAssertTrue(current.label.contains("Cabin"))
  }
}
