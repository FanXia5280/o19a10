import Foundation
import XCTest
@testable import HeZhangCore

final class MoneyAndCalculationTests: XCTestCase {
    private func members(_ count: Int) -> [Member] {
        (0..<count).map { Member(name: "成员\($0 + 1)", colorIndex: $0) }
    }

    func testMoneyParsesIntegerAndOneOrTwoFractionalDigits() throws {
        XCTAssertEqual(try Money.parse("1"), 100)
        XCTAssertEqual(try Money.parse("1.2"), 120)
        XCTAssertEqual(try Money.parse("0.01"), 1)
        XCTAssertEqual(try Money.parse(" 00012.30\n"), 1_230)
        XCTAssertEqual(try Money.parse("999999.99"), LedgerLimits.maximumAmountCents)
    }

    func testMoneyRejectsZeroNegativeLocalePunctuationAndExcessPrecision() {
        for value in ["", " ", "0", "0.00", "-1", "+1", "1e2", "NaN", "∞", "1,000", "1,23", "1.234", "1.", ".1", "1..2", "１.００", "١.٢", "1 2", "¥1"] {
            XCTAssertThrowsError(try Money.parse(value), "Unexpectedly accepted: \(value)")
        }
    }

    func testMoneyRejectsOverflowAndSingleExpenseLimit() {
        for value in ["1000000", "9223372036854775807", "92233720368547758.08", String(repeating: "9", count: 100)] {
            XCTAssertThrowsError(try Money.parse(value))
        }
        XCTAssertThrowsError(try Money.parse("1000000")) { XCTAssertEqual($0 as? LedgerError, .amountTooLarge) }
    }

    func testSettlementParserAllowsAccumulatedDebtsButStillChecksPrecisionAndBound() throws {
        XCTAssertEqual(try Money.parseSettlement("1000000.01"), 100_000_001)
        XCTAssertEqual(try Money.parseSettlement(Money.format(LedgerLimits.maximumSettlementCents)),
                       LedgerLimits.maximumSettlementCents)
        XCTAssertThrowsError(try Money.parseSettlement(Money.format(LedgerLimits.maximumSettlementCents + 1)))
        for text in ["0", "-0.01", "1.234", "1e6", "9223372036854775807"] {
            XCTAssertThrowsError(try Money.parseSettlement(text))
        }
    }

    func testFormattingHasTwoFractionalDigitsAndSafelyHandlesSignedExtremes() {
        XCTAssertEqual(Money.format(0), "0.00")
        XCTAssertEqual(Money.format(1), "0.01")
        XCTAssertEqual(Money.format(12_345), "123.45")
        XCTAssertEqual(Money.format(-1), "−0.01")
        XCTAssertEqual(Money.format(Int64.min), "−92233720368547758.08")
        XCTAssertEqual(Money.format(Int64.max), "92233720368547758.07")
    }

    func testSplitsForEverySupportedParticipantCountConserveEveryFen() throws {
        for count in LedgerLimits.minimumParticipants...LedgerLimits.maximumParticipants {
            let ids = members(count).map(\.id)
            let amounts: [Int64] = [1, 2, 7, 100, 101, 36_801, LedgerLimits.maximumAmountCents]
            for amount in amounts {
                let shares = try SplitCalculator.shares(amountCents: amount, participants: ids)
                XCTAssertEqual(shares.count, count)
                XCTAssertEqual(shares.values.reduce(Int64(0), +), amount)
                let values = ids.map { shares[$0]! }
                XCTAssertLessThanOrEqual(values.max()! - values.min()!, 1)
                XCTAssertEqual(values, values.sorted(by: >), "Remainder must follow supplied stable order")
            }
        }
    }

    func testDuplicateMissingOrTooManyParticipantsAreRejected() {
        let ids = members(6).map(\.id)
        XCTAssertThrowsError(try SplitCalculator.shares(amountCents: 100, participants: [ids[0], ids[0]])) {
            XCTAssertEqual($0 as? LedgerError, .duplicateParticipants)
        }
        for invalid in [[], ids + [UUID()]] {
            XCTAssertThrowsError(try SplitCalculator.shares(amountCents: 100, participants: invalid))
        }
        XCTAssertThrowsError(try SplitCalculator.shares(amountCents: 0, participants: Array(ids.prefix(2))))
        XCTAssertThrowsError(try SplitCalculator.shares(amountCents: Int64.max, participants: Array(ids.prefix(2))))
    }

    func testBalancesPositiveMeansReceivableAndPartialSettlementReducesBothSides() throws {
        let people = members(3)
        let ids = people.map(\.id)
        var book = LedgerBook(name: "朋友聚餐", members: people,
                              expenses: [Expense(title: "午餐", amountCents: 9_000,
                                                 payerID: ids[0], participantIDs: ids)])
        var balances = try SettlementCalculator.balances(for: book)
        XCTAssertEqual(balances[ids[0]], 6_000)
        XCTAssertEqual(balances[ids[1]], -3_000)
        XCTAssertEqual(balances[ids[2]], -3_000)
        book.settlements.append(Settlement(fromMemberID: ids[1], toMemberID: ids[0], amountCents: 1_200))
        balances = try SettlementCalculator.balances(for: book)
        XCTAssertEqual(balances[ids[0]], 4_800)
        XCTAssertEqual(balances[ids[1]], -1_800)
        XCTAssertEqual(balances[ids[2]], -3_000)
        XCTAssertEqual(balances.values.reduce(Int64(0), +), 0)
    }

    func testPayerMayBeOutsideParticipants() throws {
        let people = members(3)
        let ids = people.map(\.id)
        let book = LedgerBook(name: "代付", members: people,
                              expenses: [Expense(title: "帮朋友买票", amountCents: 501,
                                                 payerID: ids[0], participantIDs: [ids[1], ids[2]])])
        let balances = try SettlementCalculator.balances(for: book)
        XCTAssertEqual(balances[ids[0]], 501)
        XCTAssertEqual(balances[ids[1]], -251)
        XCTAssertEqual(balances[ids[2]], -250)
    }

    func testRemainderUsesBookOrderEvenIfExpenseParticipantOrderDiffers() throws {
        let people = members(3)
        let ids = people.map(\.id)
        let expense = Expense(title: "咖啡", amountCents: 101, payerID: ids[2], participantIDs: [ids[1], ids[0]])
        let balances = try SettlementCalculator.balances(for: LedgerBook(name: "分摊顺序", members: people, expenses: [expense]))
        XCTAssertEqual(balances[ids[0]], -51)
        XCTAssertEqual(balances[ids[1]], -50)
        XCTAssertEqual(balances[ids[2]], 101)
    }

    func testSuggestionsAreDeterministicAndFullySettleTwoToSixMemberBooks() throws {
        for count in 2...6 {
            let people = members(count)
            let ids = people.map(\.id)
            let expenses = (0..<37).map { index in
                Expense(title: "消费\(index)", amountCents: Int64(index * 149 + 1),
                        payerID: ids[index % count], participantIDs: Array(ids.reversed()))
            }
            var book = LedgerBook(name: "测试账本", members: people, expenses: expenses)
            let suggestions = try SettlementCalculator.suggestions(for: book)
            XCTAssertEqual(suggestions, try SettlementCalculator.suggestions(for: book))
            XCTAssertLessThanOrEqual(suggestions.count, count - 1)
            for transfer in suggestions {
                XCTAssertGreaterThan(transfer.amountCents, 0)
                let current = try SettlementCalculator.balances(for: book)
                XCTAssertLessThan(current[transfer.fromMemberID]!, 0)
                XCTAssertGreaterThan(current[transfer.toMemberID]!, 0)
                book.settlements.append(Settlement(fromMemberID: transfer.fromMemberID,
                                                   toMemberID: transfer.toMemberID,
                                                   amountCents: transfer.amountCents))
            }
            XCTAssertTrue(try SettlementCalculator.balances(for: book).values.allSatisfy { $0 == 0 })
            XCTAssertTrue(try SettlementCalculator.suggestions(for: book).isEmpty)
        }
    }

    func testEmptyAndAlreadyBalancedBooksHaveNoTransfers() throws {
        let people = members(2)
        let book = LedgerBook(name: "空账本", members: people)
        XCTAssertTrue(try SettlementCalculator.suggestions(for: book).isEmpty)
        XCTAssertTrue(try SettlementCalculator.balances(for: book).values.allSatisfy { $0 == 0 })
    }

    func testInvalidReferencesDuplicatesAndOversizedValuesAreRejected() {
        let people = members(2)
        var book = LedgerBook(name: "无效", members: people)
        book.expenses = [Expense(title: "坏数据", amountCents: 100, payerID: UUID(), participantIDs: people.map(\.id))]
        XCTAssertThrowsError(try SettlementCalculator.balances(for: book)) {
            XCTAssertEqual($0 as? LedgerError, .unknownMember)
        }
        book.expenses[0].payerID = people[0].id
        book.expenses.append(book.expenses[0])
        XCTAssertThrowsError(try SettlementCalculator.balances(for: book))
        book.expenses = []
        book.settlements = [Settlement(fromMemberID: people[0].id, toMemberID: people[1].id, amountCents: Int64.max)]
        XCTAssertThrowsError(try SettlementCalculator.balances(for: book))
    }

    func testLargeValidLedgerMaintainsConservationWithoutOverflow() throws {
        let people = members(6)
        let ids = people.map(\.id)
        let expenses = (0..<LedgerLimits.maximumExpensesPerBook).map { index in
            Expense(title: "消费", amountCents: LedgerLimits.maximumAmountCents,
                    payerID: ids[index % ids.count], participantIDs: ids)
        }
        let book = LedgerBook(name: "规模上限", members: people, expenses: expenses)
        XCTAssertEqual(try SettlementCalculator.balances(for: book).values.reduce(Int64(0), +), 0)
    }

    func testMemberCountNamesAndReferencesAreValidated() {
        XCTAssertThrowsError(try SettlementCalculator.balances(for: LedgerBook(name: "少于两人", members: members(1))))
        var people = members(2)
        people[1].name = people[0].name
        XCTAssertThrowsError(try SettlementCalculator.balances(for: LedgerBook(name: "重名", members: people)))
        people[1].name = "成员2"
        people[1].id = people[0].id
        XCTAssertThrowsError(try SettlementCalculator.balances(for: LedgerBook(name: "重复编号", members: people)))
    }
}
