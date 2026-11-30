import UIKit
import XCTest
@testable import HeZhang

@MainActor
final class LedgerImageTests: XCTestCase {
    func testSingleAdvanceAndAARemainderRenderWithoutChangingBook() async throws {
        let people = [Member(name: "我", colorIndex: 0), Member(name: "小林", colorIndex: 1), Member(name: "小满", colorIndex: 2)]
        let date = Date(timeIntervalSince1970: 1_796_000_000)
        let book = LedgerBook(name: "周末小聚 · 完整账本", members: people, expenses: [
            Expense(title: "帮小林买票", amountCents: 10_000, payerID: people[0].id,
                    participantIDs: [people[1].id], category: .transport, date: date, note: "不应分享到图片的私人备注"),
            Expense(title: "一起吃晚餐", amountCents: 10_000, payerID: people[0].id,
                    participantIDs: people.map(\.id), category: .food, date: date)
        ])
        let before = book
        let snapshot = try LedgerImageSnapshot(book: book, date: date)
        let pages = try await LedgerImageRenderer.pages(for: snapshot)
        XCTAssertEqual(pages.count, 1)
        XCTAssertEqual(snapshot.totalCents, 20_000)
        let advance = try XCTUnwrap(snapshot.blocks.first { $0.id == "expense-\(book.expenses[0].id.uuidString)" })
        XCTAssertTrue(advance.text.contains("付款人  我"))
        XCTAssertTrue(advance.text.contains("小林  ¥100.00"))
        let aa = try XCTUnwrap(snapshot.blocks.first { $0.id == "expense-\(book.expenses[1].id.uuidString)" })
        XCTAssertTrue(aa.text.contains("我  ¥33.34"))
        XCTAssertTrue(aa.text.contains("小林  ¥33.33"))
        XCTAssertTrue(aa.text.contains("小满  ¥33.33"))
        XCTAssertFalse(pages.map(\.text).joined().contains("私人备注"))
        let image = try LedgerImageRenderer.render(snapshot: snapshot, page: pages[0], totalPages: pages.count)
        try assertPNG(image)
        XCTAssertEqual(book, before)
        attach(image, name: "09-ledger-share-image")
    }

    func testLongNamesAndManyRecordsPaginateWithEveryRecordExactlyOnce() async throws {
        let people = (0..<6).map { Member(name: "\($0)" + String(repeating: "名", count: 23), colorIndex: $0) }
        let date = Date(timeIntervalSince1970: 1_796_000_000)
        let expenses = (0..<18).map { index in
            Expense(title: "第\(index)笔" + String(repeating: "长标题", count: 16), amountCents: Int64(10_000 + index),
                    payerID: people[0].id, participantIDs: people.map(\.id), category: .food,
                    date: date.addingTimeInterval(Double(index)), note: String(repeating: "私人备注", count: 20))
        }
        let record = Settlement(fromMemberID: people[1].id, toMemberID: people[0].id, amountCents: 100, date: date)
        let book = LedgerBook(name: String(repeating: "长账本", count: 13), members: people, expenses: expenses, settlements: [record])
        let before = book
        let snapshot = try LedgerImageSnapshot(book: book, date: date)
        let pages = try await LedgerImageRenderer.pages(for: snapshot)
        XCTAssertGreaterThan(pages.count, 2)
        let ids = pages.flatMap { $0.blocks.map(\.id) }
        XCTAssertEqual(ids, snapshot.blocks.map(\.id))
        XCTAssertEqual(Set(ids).count, ids.count)
        for expense in expenses { XCTAssertEqual(ids.filter { $0 == "expense-\(expense.id.uuidString)" }.count, 1) }
        XCTAssertEqual(ids.filter { $0 == "settlement-\(record.id.uuidString)" }.count, 1)
        XCTAssertTrue(pages.map(\.text).joined().contains(people[5].name))
        XCTAssertFalse(pages.map(\.text).joined().contains("私人备注"))
        for page in pages { XCTAssertLessThanOrEqual(page.height, LedgerImageRenderer.maximumHeight) }
        let last = try XCTUnwrap(pages.last)
        let image = try LedgerImageRenderer.render(snapshot: snapshot, page: last, totalPages: pages.count)
        try assertPNG(image)
        XCTAssertEqual(book, before)
        attach(image, name: "10-ledger-share-page-image")
    }

    func testEmptyBookHasShareableOverviewAndMemberSummaries() async throws {
        let book = LedgerBook(name: "还没开始的旅行", members: [Member(name: "我"), Member(name: "小林", colorIndex: 1)])
        let snapshot = try LedgerImageSnapshot(book: book)
        let pages = try await LedgerImageRenderer.pages(for: snapshot)
        XCTAssertEqual(pages.count, 1)
        XCTAssertEqual(snapshot.totalCents, 0)
        XCTAssertTrue(pages[0].text.contains("¥0.00"))
        XCTAssertTrue(pages[0].text.contains("还没有消费记录"))
        XCTAssertTrue(pages[0].text.contains("还没有已记录转账"))
        try assertPNG(LedgerImageRenderer.render(snapshot: snapshot, page: pages[0], totalPages: 1))
    }

    func testInvalidMemberReferenceCannotProduceMisleadingLedgerImage() {
        let people = [Member(name: "我"), Member(name: "小林", colorIndex: 1)]
        let invalid = LedgerBook(name: "需要检查", members: people, expenses: [
            Expense(title: "错误成员", amountCents: 100, payerID: UUID(), participantIDs: [people[0].id])
        ])
        XCTAssertThrowsError(try LedgerImageSnapshot(book: invalid))
    }

    private func assertPNG(_ image: UIImage, file: StaticString = #filePath, line: UInt = #line) throws {
        let data = try XCTUnwrap(image.pngData(), file: file, line: line)
        XCTAssertEqual(Array(data.prefix(8)), [137, 80, 78, 71, 13, 10, 26, 10], file: file, line: line)
        let decoded = try XCTUnwrap(UIImage(data: data)?.cgImage, file: file, line: line)
        XCTAssertEqual(decoded.width, Int(LedgerImageRenderer.width * LedgerImageRenderer.scale), file: file, line: line)
        XCTAssertGreaterThan(decoded.height, 200, file: file, line: line)
        XCTAssertLessThanOrEqual(decoded.height, Int(LedgerImageRenderer.maximumHeight * LedgerImageRenderer.scale), file: file, line: line)
    }
    private func attach(_ image: UIImage, name: String) {
        let attachment = XCTAttachment(image: image)
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
    }
}
