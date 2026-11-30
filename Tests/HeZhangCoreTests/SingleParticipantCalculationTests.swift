import Foundation
import XCTest
@testable import HeZhangCore

final class SingleParticipantCalculationTests: XCTestCase {
    private func members() -> [Member] {
        [Member(name: "我", colorIndex: 0), Member(name: "朋友", colorIndex: 1),
         Member(name: "同伴", colorIndex: 2)]
    }

    func testSingleParticipantBearsEveryFenIncludingMinimumAndMaximumAmounts() throws {
        let participant = UUID()
        let amounts: [Int64] = [1, 101, 12_345, LedgerLimits.maximumAmountCents]
        for amount in amounts {
            XCTAssertEqual(try SplitCalculator.shares(amountCents: amount, participants: [participant]),
                           [participant: amount])
        }
    }

    func testOneParticipantLimitsAreIndependentFromTwoMemberBookMinimum() throws {
        XCTAssertEqual(LedgerLimits.minimumMembers, 2)
        XCTAssertEqual(LedgerLimits.maximumMembers, 6)
        XCTAssertEqual(LedgerLimits.minimumParticipants, 1)
        XCTAssertEqual(LedgerLimits.maximumParticipants, 6)
        let people = members()
        let soleMember = people[0]
        let expense = Expense(title: "自己承担", amountCents: 100,
                              payerID: soleMember.id, participantIDs: [soleMember.id])
        XCTAssertNoThrow(try SplitCalculator.shares(amountCents: 100, participants: [soleMember.id]))
        XCTAssertThrowsError(try SettlementCalculator.balances(for:
            LedgerBook(name: "仍不可创建单人账本", members: [soleMember], expenses: [expense]))) {
            XCTAssertEqual($0 as? LedgerError, .invalidMemberCount)
        }
        for participants in [[UUID](), (0..<7).map { _ in UUID() }] {
            XCTAssertThrowsError(try SplitCalculator.shares(amountCents: 100, participants: participants)) {
                XCTAssertEqual($0 as? LedgerError, .invalidParticipantCount)
            }
        }
    }

    func testPayingForOneFriendSuggestsFriendToPayerForTheFullAmount() throws {
        let people = members()
        let payer = people[0].id
        let friend = people[1].id
        let amounts: [Int64] = [1, 10_000, 12_345, LedgerLimits.maximumAmountCents]
        for amount in amounts {
            let book = LedgerBook(name: "替朋友付", members: people,
                                  expenses: [Expense(title: "朋友的车票", amountCents: amount,
                                                     payerID: payer, participantIDs: [friend])])
            XCTAssertEqual(try SettlementCalculator.balances(for: book),
                           [payer: amount, friend: -amount, people[2].id: 0])
            XCTAssertEqual(try SettlementCalculator.suggestions(for: book),
                           [TransferSuggestion(fromMemberID: friend, toMemberID: payer, amountCents: amount)])
        }
    }

    func testPayerAsOnlyParticipantHasZeroBalanceAndNoTransfer() throws {
        let people = members()
        for payer in people {
            let book = LedgerBook(name: "自己付自己承担", members: people,
                                  expenses: [Expense(title: "自己的咖啡", amountCents: 2_901,
                                                     payerID: payer.id, participantIDs: [payer.id])])
            XCTAssertEqual(try SettlementCalculator.balances(for: book),
                           Dictionary(uniqueKeysWithValues: people.map { ($0.id, Int64(0)) }))
            XCTAssertTrue(try SettlementCalculator.suggestions(for: book).isEmpty)
        }
    }

    func testMultiPersonAARemainderAndMixedSingleBearerExpensesRemainExact() throws {
        let people = members()
        let ids = people.map(\.id)
        let aa = Expense(title: "三人晚餐", amountCents: 10_000, payerID: ids[0], participantIDs: ids)
        let aaOnly = LedgerBook(name: "多人 AA", members: people, expenses: [aa])
        XCTAssertEqual(try SplitCalculator.shares(amountCents: aa.amountCents, participants: ids),
                       [ids[0]: 3_334, ids[1]: 3_333, ids[2]: 3_333])
        XCTAssertEqual(try SettlementCalculator.balances(for: aaOnly),
                       [ids[0]: 6_666, ids[1]: -3_333, ids[2]: -3_333])
        XCTAssertEqual(try SettlementCalculator.suggestions(for: aaOnly), [
            TransferSuggestion(fromMemberID: ids[1], toMemberID: ids[0], amountCents: 3_333),
            TransferSuggestion(fromMemberID: ids[2], toMemberID: ids[0], amountCents: 3_333)
        ])

        var mixed = aaOnly
        mixed.expenses.append(Expense(title: "替朋友买票", amountCents: 2_501,
                                      payerID: ids[0], participantIDs: [ids[1]]))
        mixed.expenses.append(Expense(title: "同伴自己的咖啡", amountCents: 999,
                                      payerID: ids[2], participantIDs: [ids[2]]))
        XCTAssertEqual(try SettlementCalculator.balances(for: mixed),
                       [ids[0]: 9_167, ids[1]: -5_834, ids[2]: -3_333])
        XCTAssertEqual(try SettlementCalculator.suggestions(for: mixed), [
            TransferSuggestion(fromMemberID: ids[1], toMemberID: ids[0], amountCents: 5_834),
            TransferSuggestion(fromMemberID: ids[2], toMemberID: ids[0], amountCents: 3_333)
        ])
        for transfer in try SettlementCalculator.suggestions(for: mixed) {
            mixed.settlements.append(Settlement(fromMemberID: transfer.fromMemberID,
                                                toMemberID: transfer.toMemberID,
                                                amountCents: transfer.amountCents))
        }
        XCTAssertTrue(try SettlementCalculator.balances(for: mixed).values.allSatisfy { $0 == 0 })
        XCTAssertTrue(try SettlementCalculator.suggestions(for: mixed).isEmpty)
    }

    func testSingleParticipantStillRejectsAnUnknownBookMember() {
        let people = members()
        let book = LedgerBook(name: "无效承担者", members: people,
                              expenses: [Expense(title: "坏引用", amountCents: 100,
                                                 payerID: people[0].id, participantIDs: [UUID()])])
        XCTAssertThrowsError(try SettlementCalculator.balances(for: book)) {
            XCTAssertEqual($0 as? LedgerError, .unknownMember)
        }
    }
}
