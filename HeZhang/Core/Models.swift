import Foundation

public enum LedgerLimits {
    public static let maximumAmountCents: Int64 = 99_999_999
    /// A book always represents at least two people, independently of each expense.
    public static let minimumMembers = 2
    public static let maximumMembers = 6
    /// A single member may bear the full expense, including when another member paid.
    public static let minimumParticipants = 1
    public static let maximumParticipants = 6
    public static let maximumBooks = 200
    public static let maximumExpensesPerBook = 10_000
    public static let maximumSettlementsPerBook = 10_000
    public static let maximumStorageBytes = 32 * 1_024 * 1_024
    public static let maximumSettlementCents = maximumAmountCents * Int64(maximumExpensesPerBook)
}

public enum LedgerError: LocalizedError, Equatable {
    case invalidAmount
    case amountTooLarge
    case invalidParticipantCount
    case duplicateParticipants
    case unknownMember
    case invalidMemberCount
    case emptyName
    case nameTooLong
    case duplicateMemberName
    case invalidTitle
    case invalidNote
    case invalidEmoji
    case duplicateIdentifier
    case missingBook
    case missingExpense
    case missingSettlement
    case missingMember
    case memberInUse
    case bookLimitReached
    case recordLimitReached
    case invalidSettlement
    case settlementTooLarge
    case arithmeticOverflow
    case invalidData
    case unsupportedSchema(Int)
    case recoveryRequired
    case exportBeforeReset
    case resetNotNeeded
    case storageTooLarge

    public var errorDescription: String? {
        switch self {
        case .invalidAmount: return "请输入大于 0 的金额，最多保留两位小数。"
        case .amountTooLarge: return "单笔金额不能超过 ¥999,999.99。"
        case .invalidParticipantCount: return "每笔消费需要选择 1–6 位承担成员。"
        case .duplicateParticipants: return "承担成员不能重复。"
        case .unknownMember: return "账单中包含不属于此账本的成员。"
        case .invalidMemberCount: return "每个账本需要 2–6 位成员。"
        case .emptyName: return "名称不能为空。"
        case .nameTooLong: return "账本名称最多 40 个字，成员名称最多 24 个字。"
        case .duplicateMemberName: return "同一账本内的成员名称不能重复。"
        case .invalidTitle: return "消费名称不能为空，且最多 60 个字。"
        case .invalidNote: return "备注最多 500 个字。"
        case .invalidEmoji: return "请选择一个账本图标。"
        case .duplicateIdentifier: return "数据中存在重复编号，操作未保存。"
        case .missingBook: return "找不到这个账本。"
        case .missingExpense: return "找不到这笔消费。"
        case .missingSettlement: return "找不到这笔结清记录。"
        case .missingMember: return "找不到这位成员。"
        case .memberInUse: return "这位成员已有消费或结清记录，不能删除。"
        case .bookLimitReached: return "最多可创建 200 个账本。"
        case .recordLimitReached: return "一个账本最多保存 10,000 笔消费和 10,000 笔结清记录。"
        case .invalidSettlement: return "请选择一位待付款成员和一位待收款成员。"
        case .settlementTooLarge: return "本次结清金额不能超过双方当前可结清的金额。"
        case .arithmeticOverflow: return "金额累计超出安全范围，操作未保存。"
        case .invalidData: return "账本文件内容不完整或不符合规则。"
        case .unsupportedSchema(let version): return "账本文件版本（\(version)）暂不受支持，请保留原文件并更新应用。"
        case .recoveryRequired: return "本地文件需要恢复。请先导出原文件备份，再确认重置；原数据不会被覆盖。"
        case .exportBeforeReset: return "请先成功导出当前原文件；若文件发生变化，需要重新导出后再重置。"
        case .resetNotNeeded: return "当前账本文件无需恢复重置。"
        case .storageTooLarge: return "账本文件过大，暂时无法载入或保存；原文件已保留。"
        }
    }
}

public struct Member: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var colorIndex: Int

    public init(id: UUID = UUID(), name: String, colorIndex: Int = 0) {
        self.id = id
        self.name = name
        self.colorIndex = colorIndex
    }
}

public enum ExpenseCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case food, transport, stay, shopping, entertainment, other

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .food: return "餐饮"
        case .transport: return "交通"
        case .stay: return "住宿"
        case .shopping: return "购物"
        case .entertainment: return "娱乐"
        case .other: return "其他"
        }
    }

    public var symbol: String {
        switch self {
        case .food: return "fork.knife"
        case .transport: return "tram.fill"
        case .stay: return "bed.double.fill"
        case .shopping: return "bag.fill"
        case .entertainment: return "sparkles"
        case .other: return "square.grid.2x2.fill"
        }
    }
}

public struct Expense: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var amountCents: Int64
    public var payerID: UUID
    public var participantIDs: [UUID]
    public var category: ExpenseCategory
    public var date: Date
    public var note: String

    public init(id: UUID = UUID(), title: String, amountCents: Int64,
                payerID: UUID, participantIDs: [UUID], category: ExpenseCategory = .other,
                date: Date = Date(), note: String = "") {
        self.id = id
        self.title = title
        self.amountCents = amountCents
        self.payerID = payerID
        self.participantIDs = participantIDs
        self.category = category
        self.date = date
        self.note = note
    }
}

public struct Settlement: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var fromMemberID: UUID
    public var toMemberID: UUID
    public var amountCents: Int64
    public var date: Date

    public init(id: UUID = UUID(), fromMemberID: UUID, toMemberID: UUID,
                amountCents: Int64, date: Date = Date()) {
        self.id = id
        self.fromMemberID = fromMemberID
        self.toMemberID = toMemberID
        self.amountCents = amountCents
        self.date = date
    }
}

public struct LedgerBook: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var emoji: String
    public var createdAt: Date
    public var members: [Member]
    public var expenses: [Expense]
    public var settlements: [Settlement]
    public var isDemo: Bool

    public init(id: UUID = UUID(), name: String, emoji: String = "🌿", createdAt: Date = Date(),
                members: [Member], expenses: [Expense] = [], settlements: [Settlement] = [],
                isDemo: Bool = false) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.createdAt = createdAt
        self.members = members
        self.expenses = expenses
        self.settlements = settlements
        self.isDemo = isDemo
    }
}

public struct TransferSuggestion: Identifiable, Equatable, Sendable {
    public var fromMemberID: UUID
    public var toMemberID: UUID
    public var amountCents: Int64
    public var id: String { "\(fromMemberID.uuidString):\(toMemberID.uuidString)" }

    public init(fromMemberID: UUID, toMemberID: UUID, amountCents: Int64) {
        self.fromMemberID = fromMemberID
        self.toMemberID = toMemberID
        self.amountCents = amountCents
    }
}

// These checks also run when loading disk data, so a malformed archive can never
// silently become a new, empty ledger on the next write.
enum LedgerValidation {
    static func clean(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func name(_ value: String, maximum: Int) throws {
        guard !clean(value).isEmpty else { throw LedgerError.emptyName }
        guard value.count <= maximum else { throw LedgerError.nameTooLong }
    }

    static func all(_ books: [LedgerBook]) throws {
        guard books.count <= LedgerLimits.maximumBooks else { throw LedgerError.bookLimitReached }
        guard Set(books.map(\.id)).count == books.count else { throw LedgerError.duplicateIdentifier }
        for book in books { try self.book(book) }
    }

    static func book(_ book: LedgerBook) throws {
        try name(book.name, maximum: 40)
        guard !clean(book.emoji).isEmpty, book.emoji.count <= 4 else { throw LedgerError.invalidEmoji }
        guard book.createdAt.timeIntervalSince1970.isFinite else { throw LedgerError.invalidData }
        guard (LedgerLimits.minimumMembers...LedgerLimits.maximumMembers).contains(book.members.count) else {
            throw LedgerError.invalidMemberCount
        }
        let ids = Set(book.members.map(\.id))
        guard ids.count == book.members.count else { throw LedgerError.duplicateIdentifier }
        var names = Set<String>()
        for member in book.members {
            try name(member.name, maximum: 24)
            let key = clean(member.name).folding(options: [.caseInsensitive, .diacriticInsensitive],
                                                locale: Locale(identifier: "zh_CN"))
            guard names.insert(key).inserted else { throw LedgerError.duplicateMemberName }
            guard (0..<6).contains(member.colorIndex) else { throw LedgerError.invalidData }
        }
        guard book.expenses.count <= LedgerLimits.maximumExpensesPerBook,
              book.settlements.count <= LedgerLimits.maximumSettlementsPerBook else {
            throw LedgerError.recordLimitReached
        }
        guard Set(book.expenses.map(\.id)).count == book.expenses.count,
              Set(book.settlements.map(\.id)).count == book.settlements.count else {
            throw LedgerError.duplicateIdentifier
        }
        for expense in book.expenses { try self.expense(expense, memberIDs: ids) }
        for settlement in book.settlements { try self.settlement(settlement, memberIDs: ids) }
    }

    static func expense(_ expense: Expense, memberIDs: Set<UUID>) throws {
        guard !clean(expense.title).isEmpty, expense.title.count <= 60 else { throw LedgerError.invalidTitle }
        guard expense.note.count <= 500 else { throw LedgerError.invalidNote }
        try Money.validate(expense.amountCents)
        try SplitCalculator.validateParticipants(expense.participantIDs)
        guard memberIDs.contains(expense.payerID),
              expense.participantIDs.allSatisfy({ memberIDs.contains($0) }) else {
            throw LedgerError.unknownMember
        }
        guard expense.date.timeIntervalSince1970.isFinite else { throw LedgerError.invalidData }
    }

    static func settlement(_ settlement: Settlement, memberIDs: Set<UUID>) throws {
        guard settlement.fromMemberID != settlement.toMemberID else { throw LedgerError.invalidSettlement }
        guard memberIDs.contains(settlement.fromMemberID), memberIDs.contains(settlement.toMemberID) else {
            throw LedgerError.unknownMember
        }
        guard settlement.amountCents > 0 else { throw LedgerError.invalidAmount }
        guard settlement.amountCents <= LedgerLimits.maximumSettlementCents else {
            throw LedgerError.settlementTooLarge
        }
        guard settlement.date.timeIntervalSince1970.isFinite else { throw LedgerError.invalidData }
    }
}
