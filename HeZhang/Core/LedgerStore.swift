#if canImport(Combine)
import Foundation
import Combine

private struct LedgerArchive: Codable {
    var schemaVersion: Int
    var books: [LedgerBook]
    var selectedBookID: UUID?

    init(books: [LedgerBook], selectedBookID: UUID?) {
        schemaVersion = 1
        self.books = books
        self.selectedBookID = selectedBookID
    }
}

/// All mutations are validated, written atomically, then published. Failed writes
/// leave both the visible state and last successful on-disk archive intact.
@MainActor
public final class LedgerStore: ObservableObject {
    @Published public private(set) var books: [LedgerBook] = []
    @Published public var selectedBookID: UUID? = nil {
        didSet { persistSelection(previous: oldValue) }
    }
    @Published public var persistenceError: String? = nil
    @Published public private(set) var recoveryRequired = false
    public private(set) var storageFileURL: URL
    public private(set) var lastRecoveryBackupURL: URL?
    public private(set) var lastImportBackupURL: URL?

    private var applyingSnapshot = false
    private var lastExportedBackupURL: URL?

    public var selectedBook: LedgerBook? {
        books.first(where: { $0.id == selectedBookID }) ?? books.first
    }

    public init(directory: URL? = nil) {
        let applicationSupport = FileManager.default.urls(for: .applicationSupportDirectory,
                                                          in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
                .appendingPathComponent("Library/Application Support", isDirectory: true)
        let base = directory ?? applicationSupport.appendingPathComponent("HeZhang", isDirectory: true)
        storageFileURL = base.appendingPathComponent("ledger.json", isDirectory: false)
        load()
    }

    @discardableResult
    public func createBook(name: String, emoji: String, memberNames: [String]) throws -> UUID {
        try requireWritable()
        let members = memberNames.enumerated().map {
            Member(name: LedgerValidation.clean($0.element), colorIndex: $0.offset % 6)
        }
        let book = LedgerBook(name: LedgerValidation.clean(name), emoji: LedgerValidation.clean(emoji), members: members)
        var updated = books
        updated.append(book)
        try commit(updated, selected: book.id)
        return book.id
    }

    public func updateBook(id: UUID, name: String, emoji: String) throws {
        try mutateBook(id) { book in
            book.name = LedgerValidation.clean(name)
            book.emoji = LedgerValidation.clean(emoji)
        }
    }

    public func deleteBook(id: UUID) throws {
        try requireWritable()
        guard books.contains(where: { $0.id == id }) else { throw LedgerError.missingBook }
        let updated = books.filter { $0.id != id }
        let selected = selectedBookID == id ? updated.first?.id : selectedBookID
        try commit(updated, selected: selected)
    }

    @discardableResult
    public func addMember(name: String, to bookID: UUID) throws -> UUID {
        let memberID = UUID()
        try mutateBook(bookID) { book in
            guard book.members.count < LedgerLimits.maximumMembers else { throw LedgerError.invalidMemberCount }
            let usedColors = Set(book.members.map(\.colorIndex))
            let color = (0..<6).first(where: { !usedColors.contains($0) }) ?? 0
            book.members.append(Member(id: memberID, name: LedgerValidation.clean(name), colorIndex: color))
        }
        return memberID
    }

    public func updateMember(id: UUID, in bookID: UUID, name: String) throws {
        try mutateBook(bookID) { book in
            guard let index = book.members.firstIndex(where: { $0.id == id }) else { throw LedgerError.missingMember }
            book.members[index].name = LedgerValidation.clean(name)
        }
    }

    public func deleteMember(id: UUID, from bookID: UUID) throws {
        try mutateBook(bookID) { book in
            guard book.members.contains(where: { $0.id == id }) else { throw LedgerError.missingMember }
            guard book.members.count > LedgerLimits.minimumMembers else { throw LedgerError.invalidMemberCount }
            let usedInExpense = book.expenses.contains { $0.payerID == id || $0.participantIDs.contains(id) }
            let usedInSettlement = book.settlements.contains { $0.fromMemberID == id || $0.toMemberID == id }
            guard !usedInExpense, !usedInSettlement else { throw LedgerError.memberInUse }
            book.members.removeAll { $0.id == id }
        }
    }

    public func addExpense(_ expense: Expense, to bookID: UUID) throws {
        try mutateBook(bookID) { book in
            guard !book.expenses.contains(where: { $0.id == expense.id }) else { throw LedgerError.duplicateIdentifier }
            var value = expense
            value.title = LedgerValidation.clean(value.title)
            value.note = LedgerValidation.clean(value.note)
            book.expenses.append(value)
        }
    }

    public func updateExpense(_ expense: Expense, in bookID: UUID) throws {
        try mutateBook(bookID) { book in
            guard let index = book.expenses.firstIndex(where: { $0.id == expense.id }) else {
                throw LedgerError.missingExpense
            }
            var value = expense
            value.title = LedgerValidation.clean(value.title)
            value.note = LedgerValidation.clean(value.note)
            book.expenses[index] = value
        }
    }

    public func deleteExpense(id: UUID, from bookID: UUID) throws {
        try mutateBook(bookID) { book in
            guard book.expenses.contains(where: { $0.id == id }) else { throw LedgerError.missingExpense }
            book.expenses.removeAll { $0.id == id }
        }
    }

    public func addSettlement(_ settlement: Settlement, to bookID: UUID) throws {
        try mutateBook(bookID) { book in
            guard !book.settlements.contains(where: { $0.id == settlement.id }) else {
                throw LedgerError.duplicateIdentifier
            }
            try LedgerValidation.settlement(settlement, memberIDs: Set(book.members.map(\.id)))
            let balances = try SettlementCalculator.balances(for: book)
            guard let from = balances[settlement.fromMemberID], let to = balances[settlement.toMemberID],
                  from < 0, to > 0 else { throw LedgerError.invalidSettlement }
            let owed = Int64(0).subtractingReportingOverflow(from)
            guard !owed.overflow else { throw LedgerError.arithmeticOverflow }
            guard settlement.amountCents <= min(owed.partialValue, to) else { throw LedgerError.settlementTooLarge }
            book.settlements.append(settlement)
        }
    }

    public func deleteSettlement(id: UUID, from bookID: UUID) throws {
        try mutateBook(bookID) { book in
            guard book.settlements.contains(where: { $0.id == id }) else { throw LedgerError.missingSettlement }
            book.settlements.removeAll { $0.id == id }
        }
    }

    @discardableResult
    public func createDemoBook() throws -> UUID {
        try requireWritable()
        let members = [Member(name: "小林", colorIndex: 0), Member(name: "阿宁", colorIndex: 1),
                       Member(name: "小满", colorIndex: 2), Member(name: "乐乐", colorIndex: 3)]
        let ids = members.map(\.id)
        let now = Date()
        let expenses = [
            Expense(title: "周末一起吃火锅", amountCents: 36_800, payerID: ids[0],
                    participantIDs: ids, category: .food, date: now.addingTimeInterval(-86_400), note: "演示数据，可随时删除"),
            Expense(title: "去海边的车费", amountCents: 12_600, payerID: ids[1],
                    participantIDs: ids, category: .transport, date: now.addingTimeInterval(-3_600), note: "演示数据"),
            Expense(title: "两个人的咖啡", amountCents: 6_501, payerID: ids[2],
                    participantIDs: [ids[0], ids[2]], category: .food, date: now, note: "演示：分摊只差一分钱时按成员顺序分配")
        ]
        let book = LedgerBook(name: "海边周末 · 演示", emoji: "🏖️", members: members,
                              expenses: expenses, isDemo: true)
        var updated = books
        updated.append(book)
        try commit(updated, selected: book.id)
        return book.id
    }

    /// Exports the original bytes, including an unreadable/corrupt archive. No
    /// decoding or rewriting is involved. Keep this URL alive while sharing it.
    public func exportBackup() throws -> URL {
        let manager = FileManager.default
        let exportDirectory = manager.temporaryDirectory.appendingPathComponent("HeZhangBackups", isDirectory: true)
        try manager.createDirectory(at: exportDirectory, withIntermediateDirectories: true)
        let url = exportDirectory.appendingPathComponent("合账备份-\(UUID().uuidString).json")
        if manager.fileExists(atPath: storageFileURL.path) {
            try manager.copyItem(at: storageFileURL, to: url)
            lastExportedBackupURL = url
        } else {
            guard !recoveryRequired else { throw LedgerError.recoveryRequired }
            try encodedArchive(books: books, selected: selectedBookID).write(to: url, options: .atomic)
        }
        return url
    }

    /// Replaces the entire document only after strict validation. The caller owns
    /// security-scoped access to a document-picker URL and confirms replacement.
    public func importBackup(from url: URL) throws {
        try requireWritable()
        let archive = try readArchive(from: url)
        let manager = FileManager.default
        var preservedURL: URL?
        if manager.fileExists(atPath: storageFileURL.path) {
            let backupDirectory = storageFileURL.deletingLastPathComponent()
                .appendingPathComponent("ImportBackups", isDirectory: true)
            try manager.createDirectory(at: backupDirectory, withIntermediateDirectories: true)
            let copyURL = backupDirectory.appendingPathComponent("before-import-\(UUID().uuidString).json")
            try manager.copyItem(at: storageFileURL, to: copyURL)
            preservedURL = copyURL
        }
        try commit(archive.books, selected: archive.selectedBookID)
        lastImportBackupURL = preservedURL
    }

    /// Call only following an explicit destructive-action confirmation in the UI.
    /// A successful raw export is mandatory. A second durable copy of the original
    /// is retained beside the archive before an empty archive is atomically saved.
    public func resetAfterExport() throws {
        guard recoveryRequired else { throw LedgerError.resetNotNeeded }
        let manager = FileManager.default
        guard let exportedURL = lastExportedBackupURL,
              manager.fileExists(atPath: exportedURL.path),
              manager.fileExists(atPath: storageFileURL.path),
              manager.contentsEqual(atPath: exportedURL.path, andPath: storageFileURL.path) else {
            throw LedgerError.exportBeforeReset
        }
        let backupDirectory = storageFileURL.deletingLastPathComponent()
            .appendingPathComponent("RecoveryBackups", isDirectory: true)
        try manager.createDirectory(at: backupDirectory, withIntermediateDirectories: true)
        let preservedURL = backupDirectory.appendingPathComponent("original-\(UUID().uuidString).json")
        try manager.copyItem(at: storageFileURL, to: preservedURL)
        do {
            let data = try encodedArchive(books: [], selected: nil)
            try data.write(to: storageFileURL, options: .atomic)
            applyingSnapshot = true
            books = []
            selectedBookID = nil
            recoveryRequired = false
            persistenceError = nil
            applyingSnapshot = false
            lastRecoveryBackupURL = preservedURL
            lastExportedBackupURL = nil
        } catch {
            persistenceError = "恢复未完成，原文件及备份仍已保留：\(error.localizedDescription)"
            throw error
        }
    }

    private func mutateBook(_ id: UUID, _ mutation: (inout LedgerBook) throws -> Void) throws {
        try requireWritable()
        guard let index = books.firstIndex(where: { $0.id == id }) else { throw LedgerError.missingBook }
        var updated = books
        try mutation(&updated[index])
        try commit(updated, selected: selectedBookID)
    }

    private func requireWritable() throws {
        guard !recoveryRequired else { throw LedgerError.recoveryRequired }
    }

    private func commit(_ updated: [LedgerBook], selected: UUID?) throws {
        try requireWritable()
        try LedgerValidation.all(updated)
        for book in updated { _ = try SettlementCalculator.balances(for: book) }
        let normalizedSelection = updated.contains(where: { $0.id == selected }) ? selected : updated.first?.id
        do {
            let data = try encodedArchive(books: updated, selected: normalizedSelection)
            try FileManager.default.createDirectory(at: storageFileURL.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
            try data.write(to: storageFileURL, options: .atomic)
        } catch {
            persistenceError = "保存失败，本次改动未保存：\(error.localizedDescription)"
            throw error
        }
        applyingSnapshot = true
        books = updated
        selectedBookID = normalizedSelection
        persistenceError = nil
        applyingSnapshot = false
    }

    private func encodedArchive(books: [LedgerBook], selected: UUID?) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(LedgerArchive(books: books, selectedBookID: selected))
        guard data.count <= LedgerLimits.maximumStorageBytes else { throw LedgerError.storageTooLarge }
        return data
    }

    private func load() {
        let manager = FileManager.default
        guard manager.fileExists(atPath: storageFileURL.path) else { return }
        do {
            let archive = try readArchive(from: storageFileURL)
            applyingSnapshot = true
            books = archive.books
            selectedBookID = archive.books.contains(where: { $0.id == archive.selectedBookID })
                ? archive.selectedBookID : archive.books.first?.id
            applyingSnapshot = false
        } catch {
            recoveryRequired = true
            persistenceError = "本地账本无法读取，原文件已保留。请先导出备份再恢复。\n\(error.localizedDescription)"
        }
    }

    private func readArchive(from url: URL) throws -> LedgerArchive {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        if let size = attributes[.size] as? NSNumber,
           size.int64Value > Int64(LedgerLimits.maximumStorageBytes) {
            throw LedgerError.storageTooLarge
        }
        let data = try Data(contentsOf: url)
        guard data.count <= LedgerLimits.maximumStorageBytes else { throw LedgerError.storageTooLarge }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        struct Header: Decodable { var schemaVersion: Int }
        let header = try decoder.decode(Header.self, from: data)
        guard header.schemaVersion == 1 else { throw LedgerError.unsupportedSchema(header.schemaVersion) }
        let archive = try decoder.decode(LedgerArchive.self, from: data)
        try LedgerValidation.all(archive.books)
        for book in archive.books { _ = try SettlementCalculator.balances(for: book) }
        return archive
    }

    private func persistSelection(previous: UUID?) {
        guard !applyingSnapshot, previous != selectedBookID else { return }
        guard !recoveryRequired else {
            applyingSnapshot = true
            selectedBookID = previous
            applyingSnapshot = false
            return
        }
        do {
            guard selectedBookID == nil || books.contains(where: { $0.id == selectedBookID }) else {
                throw LedgerError.missingBook
            }
            let data = try encodedArchive(books: books, selected: selectedBookID)
            try FileManager.default.createDirectory(at: storageFileURL.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
            try data.write(to: storageFileURL, options: .atomic)
            persistenceError = nil
        } catch {
            applyingSnapshot = true
            selectedBookID = previous
            applyingSnapshot = false
            persistenceError = "切换账本未能保存：\(error.localizedDescription)"
        }
    }
}
#endif
