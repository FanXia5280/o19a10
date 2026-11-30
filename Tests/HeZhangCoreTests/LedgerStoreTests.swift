#if canImport(Combine)
import Foundation
import XCTest
@testable import HeZhangCore

final class LedgerStoreTests: XCTestCase {
    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("HeZhangTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @MainActor
    func testNewInstallIsBlankAndDoesNotCreateFakeData() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LedgerStore(directory: directory)
        XCTAssertTrue(store.books.isEmpty)
        XCTAssertNil(store.selectedBook)
        XCTAssertNil(store.persistenceError)
        XCTAssertFalse(store.recoveryRequired)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.storageFileURL.path))
    }

    @MainActor
    func testMultipleBooksAndSelectedBookSurviveReload() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LedgerStore(directory: directory)
        let first = try store.createBook(name: " 旅行 ", emoji: "🌿", memberNames: ["小林", "小满"])
        let second = try store.createBook(name: "聚餐", emoji: "🍜", memberNames: ["甲", "乙", "丙"])
        XCTAssertEqual(store.selectedBookID, second)
        store.selectedBookID = first
        let loaded = LedgerStore(directory: directory)
        XCTAssertEqual(loaded.books.count, 2)
        XCTAssertEqual(loaded.selectedBookID, first)
        XCTAssertEqual(loaded.selectedBook?.name, "旅行")
        XCTAssertFalse(loaded.recoveryRequired)
        XCTAssertNil(loaded.persistenceError)
    }

    @MainActor
    func testExpenseAddEditDeleteAndSettlementPartialAndFull() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LedgerStore(directory: directory)
        let bookID = try store.createBook(name: "聚餐", emoji: "🍜", memberNames: ["甲", "乙", "丙"])
        let ids = store.selectedBook!.members.map(\.id)
        var expense = Expense(title: "午餐", amountCents: 9_000, payerID: ids[0], participantIDs: ids)
        try store.addExpense(expense, to: bookID)
        expense.amountCents = 12_000
        try store.updateExpense(expense, in: bookID)
        let partial = Settlement(fromMemberID: ids[1], toMemberID: ids[0], amountCents: 1_500)
        try store.addSettlement(partial, to: bookID)
        XCTAssertEqual(try SettlementCalculator.balances(for: store.selectedBook!)[ids[1]], -2_500)
        XCTAssertThrowsError(try store.addSettlement(Settlement(fromMemberID: ids[1], toMemberID: ids[0], amountCents: 2_501), to: bookID))
        XCTAssertEqual(store.selectedBook?.settlements.count, 1)
        for transfer in try SettlementCalculator.suggestions(for: store.selectedBook!) {
            try store.addSettlement(Settlement(fromMemberID: transfer.fromMemberID,
                                                toMemberID: transfer.toMemberID,
                                                amountCents: transfer.amountCents), to: bookID)
        }
        XCTAssertTrue(try SettlementCalculator.balances(for: store.selectedBook!).values.allSatisfy { $0 == 0 })
        try store.deleteSettlement(id: partial.id, from: bookID)
        XCTAssertEqual(try SettlementCalculator.balances(for: store.selectedBook!)[ids[1]], -1_500)
        try store.deleteExpense(id: expense.id, from: bookID)
        XCTAssertTrue(store.selectedBook!.expenses.isEmpty)
        XCTAssertFalse(LedgerStore(directory: directory).recoveryRequired)
    }

    @MainActor
    func testAccumulatedDebtCanBeSettledAboveSingleExpenseLimit() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LedgerStore(directory: directory)
        let id = try store.createBook(name: "累计", emoji: "🌿", memberNames: ["甲", "乙", "丙"])
        let members = store.selectedBook!.members.map(\.id)
        for _ in 0..<4 {
            try store.addExpense(Expense(title: "消费", amountCents: LedgerLimits.maximumAmountCents,
                                         payerID: members[0], participantIDs: [members[1], members[2]]), to: id)
        }
        let transfers = try SettlementCalculator.suggestions(for: store.selectedBook!)
        XCTAssertTrue(transfers.contains { $0.amountCents > LedgerLimits.maximumAmountCents })
        for transfer in transfers {
            try store.addSettlement(Settlement(fromMemberID: transfer.fromMemberID,
                                                toMemberID: transfer.toMemberID,
                                                amountCents: transfer.amountCents), to: id)
        }
        XCTAssertTrue(try SettlementCalculator.balances(for: store.selectedBook!).values.allSatisfy { $0 == 0 })
    }

    @MainActor
    func testMemberManagementRejectsReferencesDuplicatesAndInvalidCounts() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LedgerStore(directory: directory)
        let bookID = try store.createBook(name: "朋友", emoji: "🌿", memberNames: ["甲", "乙"])
        let ids = store.selectedBook!.members.map(\.id)
        XCTAssertThrowsError(try store.deleteMember(id: ids[1], from: bookID))
        let added = try store.addMember(name: "丙", to: bookID)
        try store.updateMember(id: added, in: bookID, name: "小满")
        XCTAssertEqual(store.selectedBook!.members.last?.name, "小满")
        XCTAssertThrowsError(try store.updateMember(id: added, in: bookID, name: " 甲 "))
        try store.addExpense(Expense(title: "餐费", amountCents: 100, payerID: ids[0], participantIDs: [ids[0], added]), to: bookID)
        XCTAssertThrowsError(try store.deleteMember(id: added, from: bookID)) { XCTAssertEqual($0 as? LedgerError, .memberInUse) }
        try store.deleteMember(id: ids[1], from: bookID)
        for name in ["丁", "戊", "己", "庚"] { try store.addMember(name: name, to: bookID) }
        XCTAssertEqual(store.selectedBook!.members.count, 6)
        XCTAssertThrowsError(try store.addMember(name: "辛", to: bookID))
    }

    @MainActor
    func testDemoBookIsExplicitAndOnlyAppearsOnRequest() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LedgerStore(directory: directory)
        XCTAssertTrue(store.books.isEmpty)
        let id = try store.createDemoBook()
        XCTAssertEqual(store.selectedBook?.id, id)
        XCTAssertTrue(store.selectedBook!.isDemo)
        XCTAssertTrue(store.selectedBook!.name.contains("演示"))
        XCTAssertFalse(store.selectedBook!.expenses.isEmpty)
        XCTAssertTrue(LedgerStore(directory: directory).selectedBook!.isDemo)
    }

    @MainActor
    func testCorruptArchiveCannotBeOverwrittenAndCanBeRecoveredOnlyAfterRawExport() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("ledger.json")
        let original = Data("{broken archive: 原始数据".utf8)
        try original.write(to: file)
        let store = LedgerStore(directory: directory)
        XCTAssertTrue(store.recoveryRequired)
        XCTAssertNotNil(store.persistenceError)
        XCTAssertTrue(store.books.isEmpty)
        XCTAssertThrowsError(try store.createBook(name: "新账本", emoji: "🌿", memberNames: ["甲", "乙"])) {
            XCTAssertEqual($0 as? LedgerError, .recoveryRequired)
        }
        XCTAssertThrowsError(try store.resetAfterExport()) { XCTAssertEqual($0 as? LedgerError, .exportBeforeReset) }
        XCTAssertEqual(try Data(contentsOf: file), original)
        let exported = try store.exportBackup()
        defer { try? FileManager.default.removeItem(at: exported) }
        XCTAssertEqual(try Data(contentsOf: exported), original)
        try store.resetAfterExport()
        XCTAssertFalse(store.recoveryRequired)
        XCTAssertNil(store.persistenceError)
        let preserved = try XCTUnwrap(store.lastRecoveryBackupURL)
        XCTAssertEqual(try Data(contentsOf: preserved), original)
        XCTAssertNotEqual(try Data(contentsOf: file), original)
        XCTAssertFalse(LedgerStore(directory: directory).recoveryRequired)
    }

    @MainActor
    func testChangedCorruptSourceRequiresAnotherExportBeforeReset() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("ledger.json")
        try Data("broken-v1".utf8).write(to: file)
        let store = LedgerStore(directory: directory)
        let export = try store.exportBackup()
        defer { try? FileManager.default.removeItem(at: export) }
        let changed = Data("broken-v2".utf8)
        try changed.write(to: file, options: .atomic)
        XCTAssertThrowsError(try store.resetAfterExport()) { XCTAssertEqual($0 as? LedgerError, .exportBeforeReset) }
        XCTAssertEqual(try Data(contentsOf: file), changed)
    }

    @MainActor
    func testUnknownSchemaIsProtectedInsteadOfTreatedAsEmpty() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("ledger.json")
        let original = Data("{\"schemaVersion\":999,\"books\":[]}".utf8)
        try original.write(to: file)
        let store = LedgerStore(directory: directory)
        XCTAssertTrue(store.recoveryRequired)
        XCTAssertTrue(store.persistenceError?.contains("999") == true)
        XCTAssertThrowsError(try store.createDemoBook())
        XCTAssertEqual(try Data(contentsOf: file), original)
    }

    @MainActor
    func testFailedSaveDoesNotPublishUnpersistedBook() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let blockedDirectory = directory.appendingPathComponent("a-file-not-a-directory")
        let sentinel = Data("do not overwrite".utf8)
        try sentinel.write(to: blockedDirectory)
        let store = LedgerStore(directory: blockedDirectory)
        XCTAssertThrowsError(try store.createBook(name: "无法保存", emoji: "🌿", memberNames: ["甲", "乙"]))
        XCTAssertTrue(store.books.isEmpty)
        XCTAssertNil(store.selectedBookID)
        XCTAssertNotNil(store.persistenceError)
        XCTAssertEqual(try Data(contentsOf: blockedDirectory), sentinel)
    }

    @MainActor
    func testBackupImportValidatesAndPreservesPreviousArchive() async throws {
        let directory = try temporaryDirectory()
        let sourceDirectory = try temporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: directory)
            try? FileManager.default.removeItem(at: sourceDirectory)
        }
        let store = LedgerStore(directory: directory)
        try store.createBook(name: "原账本", emoji: "🌿", memberNames: ["甲", "乙"])
        let previous = try Data(contentsOf: store.storageFileURL)
        let source = LedgerStore(directory: sourceDirectory)
        let importedID = try source.createDemoBook()
        try store.importBackup(from: source.storageFileURL)
        XCTAssertEqual(store.books.count, 1)
        XCTAssertEqual(store.selectedBookID, importedID)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(store.lastImportBackupURL)), previous)
        XCTAssertEqual(LedgerStore(directory: directory).selectedBookID, importedID)
        let current = try Data(contentsOf: store.storageFileURL)
        let invalid = sourceDirectory.appendingPathComponent("bad.json")
        try Data("{bad}".utf8).write(to: invalid)
        XCTAssertThrowsError(try store.importBackup(from: invalid))
        XCTAssertEqual(try Data(contentsOf: store.storageFileURL), current)
        XCTAssertEqual(store.selectedBookID, importedID)
    }

    @MainActor
    func testRecoveryModeRejectsImportEvenWhenImportFileIsValid() async throws {
        let directory = try temporaryDirectory()
        let sourceDirectory = try temporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: directory)
            try? FileManager.default.removeItem(at: sourceDirectory)
        }
        let original = Data("corrupt".utf8)
        try original.write(to: directory.appendingPathComponent("ledger.json"))
        let source = LedgerStore(directory: sourceDirectory)
        try source.createDemoBook()
        let store = LedgerStore(directory: directory)
        XCTAssertThrowsError(try store.importBackup(from: source.storageFileURL)) {
            XCTAssertEqual($0 as? LedgerError, .recoveryRequired)
        }
        XCTAssertEqual(try Data(contentsOf: store.storageFileURL), original)
    }

    @MainActor
    func testInvalidMutationLeavesDiskAndMemoryUnchanged() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LedgerStore(directory: directory)
        let id = try store.createBook(name: "正常", emoji: "🌿", memberNames: ["甲", "乙"])
        let before = try Data(contentsOf: store.storageFileURL)
        let originalBooks = store.books
        let members = store.selectedBook!.members.map(\.id)
        XCTAssertThrowsError(try store.addExpense(Expense(title: "无效", amountCents: Int64.max,
                                                         payerID: members[0], participantIDs: members), to: id))
        XCTAssertEqual(store.books, originalBooks)
        XCTAssertEqual(try Data(contentsOf: store.storageFileURL), before)
        store.selectedBookID = UUID()
        XCTAssertEqual(store.selectedBookID, id)
        XCTAssertEqual(try Data(contentsOf: store.storageFileURL), before)
        XCTAssertNotNil(store.persistenceError)
    }

    @MainActor
    func testWellFormedJSONWithInvalidMemberReferencesIsRejectedOnImportAndLoad() async throws {
        let directory = try temporaryDirectory()
        let malformedDirectory = try temporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: directory)
            try? FileManager.default.removeItem(at: malformedDirectory)
        }
        let store = LedgerStore(directory: directory)
        try store.createDemoBook()
        let original = try Data(contentsOf: store.storageFileURL)
        var document = try XCTUnwrap(JSONSerialization.jsonObject(with: original) as? [String: Any])
        var books = try XCTUnwrap(document["books"] as? [[String: Any]])
        var expenses = try XCTUnwrap(books[0]["expenses"] as? [[String: Any]])
        expenses[0]["payerID"] = UUID().uuidString
        books[0]["expenses"] = expenses
        document["books"] = books
        let malformed = try JSONSerialization.data(withJSONObject: document, options: [.sortedKeys])
        let invalidURL = malformedDirectory.appendingPathComponent("ledger.json")
        try malformed.write(to: invalidURL)
        XCTAssertThrowsError(try store.importBackup(from: invalidURL)) {
            XCTAssertEqual($0 as? LedgerError, .unknownMember)
        }
        XCTAssertEqual(try Data(contentsOf: store.storageFileURL), original)
        let invalidStore = LedgerStore(directory: malformedDirectory)
        XCTAssertTrue(invalidStore.recoveryRequired)
        XCTAssertNotNil(invalidStore.persistenceError)
        XCTAssertEqual(try Data(contentsOf: invalidURL), malformed)
    }

    @MainActor
    func testDeleteSelectedBookSelectsRemainingBookAndPersists() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LedgerStore(directory: directory)
        let first = try store.createBook(name: "一", emoji: "🌿", memberNames: ["甲", "乙"])
        let second = try store.createBook(name: "二", emoji: "🌿", memberNames: ["甲", "乙"])
        try store.deleteBook(id: second)
        XCTAssertEqual(store.selectedBookID, first)
        try store.deleteBook(id: first)
        XCTAssertNil(store.selectedBookID)
        XCTAssertTrue(LedgerStore(directory: directory).books.isEmpty)
    }
}
#endif
