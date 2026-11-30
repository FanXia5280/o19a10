import XCTest

final class HeZhangUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testCreateBookExpenseAndRecordSettlement() async throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let create = app.buttons["create-first-book"]
        if !create.isHittable { app.swipeUp() }
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        create.tap()
        let name = app.textFields["book-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap(); name.typeText("周末小聚")
        app.textFields["member-name-1"].tap()
        app.textFields["member-name-1"].typeText("小林")
        app.textFields["member-name-2"].tap()
        app.textFields["member-name-2"].typeText("小满")
        app.buttons["save-book"].tap()
        XCTAssertTrue(app.buttons["new-expense"].waitForExistence(timeout: 5))
        app.buttons["new-expense"].tap()
        let amount = app.textFields["expense-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap(); amount.typeText("100.00")
        app.textFields["expense-title"].tap()
        app.textFields["expense-title"].typeText("一起吃晚餐")
        if app.toolbars.buttons["完成"].exists { app.toolbars.buttons["完成"].tap() }
        app.buttons["save-expense"].tap()
        XCTAssertTrue(app.staticTexts["一起吃晚餐"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "01-ledger-light")
        app.tabBars.buttons["结算"].tap()
        XCTAssertTrue(app.staticTexts["这样转，就清楚了"].waitForExistence(timeout: 5))
        app.buttons["记录已转账"].firstMatch.tap()
        XCTAssertTrue(app.buttons["confirm-transfer"].waitForExistence(timeout: 5))
        app.buttons["confirm-transfer"].tap()
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["已经转过的账"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "02-settlement-light")
    }

    @MainActor
    func testDemoPresentationAndDarkMode() async throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo-preview", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        XCTAssertTrue(app.buttons["new-expense"].waitForExistence(timeout: 10))
        attachScreenshot(app, name: "03-demo-ledger")
        app.tabBars.buttons["设置"].tap()
        let appearance = app.buttons["appearance-picker"]
        XCTAssertTrue(appearance.waitForExistence(timeout: 5))
        appearance.tap()
        let dark = app.buttons["深色"]
        if dark.waitForExistence(timeout: 3) { dark.tap() }
        else { app.staticTexts["深色"].firstMatch.tap() }
        app.tabBars.buttons["账本"].tap()
        attachScreenshot(app, name: "04-demo-dark")
    }

    @MainActor
    private func attachScreenshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
