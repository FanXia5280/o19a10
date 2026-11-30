#if canImport(Combine)
import Foundation
import XCTest
@testable import HeZhangCore

final class SingleParticipantPersistenceTests: XCTestCase {
    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("HeZhangSingleBearerTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @MainActor
    func testSingleFriendAdvanceSurvivesReloadAndFullRepayment() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LedgerStore(directory: directory)
        let bookID = try store.createBook(name: "代付", emoji: "🌿", memberNames: ["我", "朋友"])
        let book = try XCTUnwrap(store.selectedBook)
        let payer = book.members[0].id
        let friend = book.members[1].id
        let expense = Expense(title: "朋友的车票", amountCents: 12_345,
                              payerID: payer, participantIDs: [friend], date: Date(timeIntervalSince1970: 1_700_000_000))
        try store.addExpense(expense, to: bookID)
        let reloaded = LedgerStore(directory: directory)
        XCTAssertFalse(reloaded.recoveryRequired)
        XCTAssertNil(reloaded.persistenceError)
        let savedBook = try XCTUnwrap(reloaded.selectedBook)
        XCTAssertEqual(savedBook.expenses, [expense])
        XCTAssertEqual(try SettlementCalculator.balances(for: savedBook), [payer: 12_345, friend: -12_345])
        XCTAssertEqual(try SettlementCalculator.suggestions(for: savedBook),
                       [TransferSuggestion(fromMemberID: friend, toMemberID: payer, amountCents: 12_345)])
        try reloaded.addSettlement(Settlement(fromMemberID: friend, toMemberID: payer, amountCents: 2_345), to: bookID)
        XCTAssertEqual(try SettlementCalculator.balances(for: XCTUnwrap(reloaded.selectedBook)),
                       [payer: 10_000, friend: -10_000])
        try reloaded.addSettlement(Settlement(fromMemberID: friend, toMemberID: payer, amountCents: 10_000), to: bookID)
        let paidBook = try XCTUnwrap(LedgerStore(directory: directory).selectedBook)
        XCTAssertEqual(paidBook.settlements.count, 2)
        XCTAssertTrue(try SettlementCalculator.balances(for: paidBook).values.allSatisfy { $0 == 0 })
        XCTAssertTrue(try SettlementCalculator.suggestions(for: paidBook).isEmpty)
    }

    @MainActor
    func testSelfBorneExpensePersistsWithoutCreatingDebt() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LedgerStore(directory: directory)
        let bookID = try store.createBook(name: "自己承担", emoji: "☕️", memberNames: ["我", "朋友"])
        let ids = try XCTUnwrap(store.selectedBook).members.map(\.id)
        let expense = Expense(title: "自己的咖啡", amountCents: 2_901,
                              payerID: ids[0], participantIDs: [ids[0]], date: Date(timeIntervalSince1970: 1_700_000_000))
        try store.addExpense(expense, to: bookID)
        let reloaded = LedgerStore(directory: directory)
        XCTAssertFalse(reloaded.recoveryRequired)
        let savedBook = try XCTUnwrap(reloaded.selectedBook)
        XCTAssertEqual(savedBook.expenses, [expense])
        XCTAssertEqual(try SettlementCalculator.balances(for: savedBook), [ids[0]: 0, ids[1]: 0])
        XCTAssertTrue(try SettlementCalculator.suggestions(for: savedBook).isEmpty)
    }

    @MainActor
    func testEditingBetweenAAAndSingleBearerPersistsTheSelectedParticipantsOnly() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LedgerStore(directory: directory)
        let bookID = try store.createBook(name: "切换承担方式", emoji: "🌿", memberNames: ["我", "朋友", "同伴"])
        let ids = try XCTUnwrap(store.selectedBook).members.map(\.id)
        var expense = Expense(title: "消费", amountCents: 10_000, payerID: ids[0], participantIDs: ids)
        try store.addExpense(expense, to: bookID)
        expense.participantIDs = [ids[1]]
        try store.updateExpense(expense, in: bookID)
        let singleBook = try XCTUnwrap(LedgerStore(directory: directory).selectedBook)
        XCTAssertEqual(singleBook.expenses.first?.participantIDs, [ids[1]])
        XCTAssertEqual(try SettlementCalculator.suggestions(for: singleBook),
                       [TransferSuggestion(fromMemberID: ids[1], toMemberID: ids[0], amountCents: 10_000)])
        expense.participantIDs = ids
        try store.updateExpense(expense, in: bookID)
        let aaBook = try XCTUnwrap(LedgerStore(directory: directory).selectedBook)
        XCTAssertEqual(aaBook.expenses.count, 1)
        XCTAssertEqual(aaBook.expenses.first?.participantIDs, ids)
        XCTAssertEqual(try SettlementCalculator.balances(for: aaBook),
                       [ids[0]: 6_666, ids[1]: -3_333, ids[2]: -3_333])
        let document = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: store.storageFileURL)) as? [String: Any])
        XCTAssertEqual(document["schemaVersion"] as? Int, 1)
    }

    @MainActor
    func testExistingSchemaOneArchiveLoadsUnchangedAndCanAddSingleBearerExpense() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = Data(Self.existingSchemaOneArchive.utf8)
        let storageFile = directory.appendingPathComponent("ledger.json")
        try original.write(to: storageFile)
        let store = LedgerStore(directory: directory)
        XCTAssertFalse(store.recoveryRequired)
        XCTAssertNil(store.persistenceError)
        XCTAssertEqual(try Data(contentsOf: storageFile), original, "Loading an existing schema must not rewrite its bytes")
        let existingBook = try XCTUnwrap(store.selectedBook)
        XCTAssertEqual(existingBook.name, "旧版三人 AA")
        XCTAssertEqual(existingBook.expenses.count, 1)
        XCTAssertEqual(existingBook.expenses[0].participantIDs.count, 3)
        let ids = existingBook.members.map(\.id)
        XCTAssertEqual(try SettlementCalculator.balances(for: existingBook),
                       [ids[0]: 6_666, ids[1]: -3_333, ids[2]: -3_333])
        try store.addExpense(Expense(title: "升级后替朋友买票", amountCents: 2_501,
                                     payerID: ids[0], participantIDs: [ids[1]]), to: existingBook.id)
        let savedBook = try XCTUnwrap(LedgerStore(directory: directory).selectedBook)
        XCTAssertEqual(savedBook.expenses.count, 2)
        XCTAssertEqual(savedBook.expenses.first, existingBook.expenses.first)
        XCTAssertEqual(try SettlementCalculator.balances(for: savedBook),
                       [ids[0]: 9_167, ids[1]: -5_834, ids[2]: -3_333])
        let document = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: storageFile)) as? [String: Any])
        XCTAssertEqual(document["schemaVersion"] as? Int, 1)
    }

    @MainActor
    func testSingleBearerBackupImportsAndReloadsWithExactBalances() async throws {
        let sourceDirectory = try temporaryDirectory()
        let destinationDirectory = try temporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: sourceDirectory)
            try? FileManager.default.removeItem(at: destinationDirectory)
        }
        let source = LedgerStore(directory: sourceDirectory)
        let bookID = try source.createBook(name: "备份代付", emoji: "🌿", memberNames: ["我", "朋友"])
        let ids = try XCTUnwrap(source.selectedBook).members.map(\.id)
        try source.addExpense(Expense(title: "朋友的票", amountCents: 10_001,
                                      payerID: ids[0], participantIDs: [ids[1]]), to: bookID)
        let backup = try source.exportBackup()
        defer { try? FileManager.default.removeItem(at: backup) }
        let destination = LedgerStore(directory: destinationDirectory)
        try destination.importBackup(from: backup)
        let imported = LedgerStore(directory: destinationDirectory)
        XCTAssertFalse(imported.recoveryRequired)
        XCTAssertEqual(imported.books, LedgerStore(directory: sourceDirectory).books)
        XCTAssertEqual(try SettlementCalculator.balances(for: XCTUnwrap(imported.selectedBook)),
                       [ids[0]: 10_001, ids[1]: -10_001])
    }

    // Literal v1.0.0 schema fixture: adding the feature must not require mode fields or a migration.
    private static let existingSchemaOneArchive = """
    {
      "schemaVersion": 1,
      "selectedBookID": "00000000-0000-0000-0000-000000000010",
      "books": [{
        "id": "00000000-0000-0000-0000-000000000010",
        "name": "旧版三人 AA",
        "emoji": "🌿",
        "createdAt": "2026-01-01T00:00:00Z",
        "isDemo": false,
        "members": [
          {"id": "00000000-0000-0000-0000-000000000001", "name": "我", "colorIndex": 0},
          {"id": "00000000-0000-0000-0000-000000000002", "name": "朋友", "colorIndex": 1},
          {"id": "00000000-0000-0000-0000-000000000003", "name": "同伴", "colorIndex": 2}
        ],
        "expenses": [{
          "id": "00000000-0000-0000-0000-000000000020",
          "title": "旧版聚餐",
          "amountCents": 10000,
          "payerID": "00000000-0000-0000-0000-000000000001",
          "participantIDs": [
            "00000000-0000-0000-0000-000000000001",
            "00000000-0000-0000-0000-000000000002",
            "00000000-0000-0000-0000-000000000003"
          ],
          "category": "food",
          "date": "2026-01-01T00:00:00Z",
          "note": "现有 schema 数据"
        }],
        "settlements": []
      }]
    }
    """
}
#endif
