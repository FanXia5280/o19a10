import CoreGraphics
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
        try reveal(create, in: app)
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
        try reveal(title, in: app)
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
            let recordTransfer = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "record-transfer-")).firstMatch
            try reveal(recordTransfer, in: app)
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
        try reveal(balanced, in: app, towardTop: true)
        let transferHistory = app.staticTexts["已经转过的账"]
        try reveal(transferHistory, in: app)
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
    func testSinglePersonAdvanceAndShareDoesNotRecordPayment() async throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let create = app.buttons["create-first-book"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        try reveal(create, in: app)
        create.tap()
        let bookName = app.textFields["book-name"]
        XCTAssertTrue(bookName.waitForExistence(timeout: 5))
        bookName.tap(); bookName.typeText("替朋友先付")
        app.textFields["member-name-1"].tap()
        app.textFields["member-name-1"].typeText("小林")
        app.textFields["member-name-2"].tap()
        app.textFields["member-name-2"].typeText("小满")
        app.buttons["save-book"].tap()
        let newExpense = app.buttons["new-expense"]
        waitUntilHittable(newExpense)
        newExpense.tap()
        let amount = app.textFields["expense-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap(); amount.typeText("100.00")
        let keyboardDone = app.buttons["dismiss-expense-keyboard"]
        waitUntilHittable(keyboardDone); keyboardDone.tap()
        let title = app.textFields["expense-title"]
        try reveal(title, in: app); title.tap(); title.typeText("帮小林买票")
        waitUntilHittable(keyboardDone); keyboardDone.tap()
        let mode = app.buttons["expense-mode-advance"]
        try reveal(mode, in: app); mode.tap()
        let friend = app.buttons["expense-participant-1"]
        try reveal(friend, in: app); friend.tap()
        let save = app.buttons["save-expense"]
        waitUntilHittable(save)
        XCTAssertTrue(save.isEnabled, "One responsible member must be enough to save")
        save.tap()
        XCTAssertTrue(app.staticTexts["帮小林买票"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "07-single-person-advance")
        app.tabBars.buttons["结算"].tap()
        let share = app.buttons["share-transfer"].firstMatch
        try reveal(share, in: app); share.tap()
        let preview = app.images["preview-image"]
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        let description = preview.value as? String ?? ""
        XCTAssertTrue(description.contains("小林转给我，人民币100.00元"), description)
        XCTAssertFalse(description.contains("图片高度"))
        attachScreenshot(app, name: "08-settlement-image-preview")
        let shareImage = app.buttons["share-settlement-image"]
        waitUntilHittable(shareImage); shareImage.tap()
        let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["关闭", "Close", "取消", "Cancel"])).firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 10), "The system activity sheet must open")
        waitUntilHittable(cancel); cancel.tap()
        let close = app.buttons["close-settlement-preview"]
        waitUntilHittable(close); close.tap()
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["已经转过的账"].exists, "Sharing must never create a settlement")
        let all = app.buttons["share-all-settlements"]
        try reveal(all, in: app, towardTop: true); all.tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        XCTAssertTrue((preview.value as? String ?? "").contains("小林转给我，人民币100.00元"))
        waitUntilHittable(close); close.tap()
        let record = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "record-transfer-")).firstMatch
        try reveal(record, in: app); record.tap()
        let transferAmount = app.textFields["transfer-amount"]
        XCTAssertTrue(transferAmount.waitForExistence(timeout: 5))
        XCTAssertEqual(transferAmount.value as? String, "100.00")
        let confirm = app.buttons["confirm-transfer"]
        waitUntilHittable(confirm); confirm.tap()
        let balanced = app.staticTexts["这一刻，账已平"]
        try reveal(balanced, in: app, towardTop: true)
        XCTAssertFalse(app.buttons["share-all-settlements"].exists)
    }

    @MainActor
    func testLedgerImageSharePreservesBookAndHidesBranding() async throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo-preview", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let shareBook = app.buttons["share-ledger-book"]
        XCTAssertTrue(shareBook.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["HÉZHÀNG"].exists)
        XCTAssertTrue(app.staticTexts["559.01"].exists)
        waitUntilHittable(shareBook); shareBook.tap()
        let preview = app.images["ledger-image-preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 30))
        var summary = preview.value as? String ?? ""
        XCTAssertTrue(summary.contains("海边周末 · 演示"), summary)
        XCTAssertTrue(summary.contains("559.01"), summary)
        for _ in 0..<5 where !summary.contains("周末一起吃火锅") {
            let next = app.buttons["ledger-share-next-page"]
            guard next.exists && next.isEnabled else { break }
            waitUntilHittable(next); next.tap()
            summary += (preview.value as? String ?? "")
        }
        XCTAssertTrue(summary.contains("周末一起吃火锅"), summary)
        XCTAssertFalse(summary.contains("演示：分摊只差一分钱"), "Notes must stay out of the shared image")
        XCTAssertFalse(summary.contains("图片高度"))
        attachScreenshot(app, name: "11-ledger-image-preview")
        let share = app.buttons["share-ledger-image"]
        waitUntilHittable(share); share.tap()
        let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["关闭", "Close", "取消", "Cancel", "完成", "Done"])).firstMatch
        guard cancel.waitForExistence(timeout: 10) else {
            let hierarchy = app.debugDescription
            attachScreenshot(app, name: "ledger-image-share-sheet-unavailable")
            XCTFail("Ledger PNG sharing must open the system activity sheet.\n\(hierarchy)")
            throw InteractionFailure.elementNotVisible("ledger image system activity sheet")
        }
        waitUntilHittable(cancel); cancel.tap()
        let close = app.buttons["close-ledger-preview"]
        waitUntilHittable(close); close.tap()
        XCTAssertTrue(shareBook.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["559.01"].exists)
        XCTAssertTrue(app.buttons["new-expense"].exists)
        XCTAssertFalse(app.staticTexts["HÉZHÀNG"].exists)
    }

    private enum InteractionFailure: Error { case elementNotVisible(String) }

    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication,
                        towardTop: Bool = false,
                        file: StaticString = #filePath, line: UInt = #line) throws {
        let scroll = app.scrollViews.allElementsBoundByIndex.first(where: { $0.isHittable })
            ?? app.scrollViews.firstMatch
        // Lazy grids do not expose offscreen members until they are scrolled
        // into view. A missing element must not prevent the scroll that creates
        // it. Once exposed, use its real frame for short, directed drags.
        for _ in 0..<12 {
            let exists = element.exists
            if exists && element.isHittable { return }
            let viewport = scroll.frame.intersection(app.frame)
            guard !viewport.isEmpty else { break }
            let target = exists ? element.frame : .zero
            let below = target.isEmpty ? !towardTop : target.midY > viewport.midY
            let distance = target.isEmpty ? viewport.height * 0.2 : abs(target.midY - viewport.midY)
            let fraction = min(CGFloat(0.30), max(CGFloat(0.08), distance / viewport.height))
            let startY = CGFloat(0.5) + (below ? fraction / 2 : -fraction / 2)
            let endY = CGFloat(0.5) + (below ? -fraction / 2 : fraction / 2)
            scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY))
                .press(forDuration: 0.05, thenDragTo:
                    scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: endY)))
        }
        if element.isHittable { return }
        attachScreenshot(app, name: "unreachable-element")
        XCTFail("Element could not be revealed: \(element); frame=\(element.frame)", file: file, line: line)
        throw InteractionFailure.elementNotVisible(element.description)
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
