import XCTest

final class HeZhangUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testCreateBookExpenseAndRecordSettlement() async throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let create = app.buttons["create-first-book"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        for _ in 0..<4 where !create.isHittable { app.swipeUp() }
        waitUntilHittable(create)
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
        let keyboardDone = app.buttons["dismiss-expense-keyboard"]
        waitUntilHittable(keyboardDone)
        keyboardDone.tap()
        let title = app.textFields["expense-title"]
        waitUntilHittable(title)
        title.tap(); title.typeText("一起吃晚餐")
        waitUntilHittable(keyboardDone)
        keyboardDone.tap()
        let saveExpense = app.buttons["save-expense"]
        waitUntilHittable(saveExpense)
        XCTAssertTrue(saveExpense.isEnabled)
        saveExpense.tap()
        XCTAssertTrue(app.staticTexts["一起吃晚餐"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "01-ledger-light")
        app.tabBars.buttons["结算"].tap()
        XCTAssertTrue(app.staticTexts["这样转，就清楚了"].waitForExistence(timeout: 5))
        // The book has three members (我、小林、小满), so both debtors
        // must repay the payer before the whole book is balanced.
        for _ in 0..<2 {
            let recordTransfer = app.buttons["记录已转账"].firstMatch
            for _ in 0..<4 where !recordTransfer.isHittable { app.swipeDown() }
            waitUntilHittable(recordTransfer)
            recordTransfer.tap()
            XCTAssertTrue(app.navigationBars["记录转账"].waitForExistence(timeout: 10))
            let confirmTransfer = app.buttons["confirm-transfer"]
            waitUntilHittable(confirmTransfer)
            XCTAssertTrue(confirmTransfer.isEnabled)
            confirmTransfer.tap()
            let dismissed = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: confirmTransfer)
            XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 10), .completed)
        }
        let balanced = app.staticTexts["这一刻，账已平"]
        for _ in 0..<4 where !balanced.isHittable { app.swipeDown() }
        XCTAssertTrue(balanced.waitForExistence(timeout: 5))
        XCTAssertTrue(balanced.isHittable)
        let transferHistory = app.staticTexts["已经转过的账"]
        for _ in 0..<5 where !transferHistory.isHittable { app.swipeUp() }
        XCTAssertTrue(transferHistory.waitForExistence(timeout: 5))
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
    private func waitUntilHittable(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let ready = expectation(for: NSPredicate(format: "exists == true AND hittable == true"), evaluatedWith: element)
        let result = XCTWaiter.wait(for: [ready], timeout: 10)
        XCTAssertEqual(result, .completed, "Element is not ready: \(element)", file: file, line: line)
    }

    @MainActor
    private func attachScreenshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
