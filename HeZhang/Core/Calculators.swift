import Foundation

public enum SplitCalculator {
    /// Remainder fen go to participants in the supplied stable order.
    /// Callers displaying a book should pass participants in book.members order.
    public static func shares(amountCents: Int64, participants: [UUID]) throws -> [UUID: Int64] {
        try Money.validate(amountCents)
        try validateParticipants(participants)
        let count = Int64(participants.count)
        let quotient = amountCents / count
        let remainder = amountCents % count
        var result: [UUID: Int64] = [:]
        for (index, id) in participants.enumerated() {
            result[id] = quotient + (Int64(index) < remainder ? 1 : 0)
        }
        return result
    }

    static func validateParticipants(_ participants: [UUID]) throws {
        guard (LedgerLimits.minimumParticipants...LedgerLimits.maximumParticipants).contains(participants.count) else {
            throw LedgerError.invalidParticipantCount
        }
        guard Set(participants).count == participants.count else { throw LedgerError.duplicateParticipants }
    }
}

public enum SettlementCalculator {
    /// Positive means receivable; negative means payable. Settlements reduce both.
    public static func balances(for book: LedgerBook) throws -> [UUID: Int64] {
        try LedgerValidation.book(book)
        var result = Dictionary(uniqueKeysWithValues: book.members.map { ($0.id, Int64(0)) })
        for expense in book.expenses {
            // Disk/input participant order never changes who gets a remainder fen.
            let participants = Set(expense.participantIDs)
            let orderedIDs = book.members.map(\.id).filter { participants.contains($0) }
            let shares = try SplitCalculator.shares(amountCents: expense.amountCents, participants: orderedIDs)
            try adjust(&result, memberID: expense.payerID, by: expense.amountCents)
            for memberID in orderedIDs {
                guard let share = shares[memberID] else { throw LedgerError.invalidData }
                try adjust(&result, memberID: memberID, by: -share)
            }
        }
        for settlement in book.settlements {
            try adjust(&result, memberID: settlement.fromMemberID, by: settlement.amountCents)
            try adjust(&result, memberID: settlement.toMemberID, by: -settlement.amountCents)
        }
        var sum: Int64 = 0
        for value in result.values {
            let next = sum.addingReportingOverflow(value)
            guard !next.overflow else { throw LedgerError.arithmeticOverflow }
            sum = next.partialValue
        }
        guard sum == 0 else { throw LedgerError.invalidData }
        return result
    }

    /// Deterministic greedy matching of the largest balances, with member-order
    /// tie breaking. This is a convenient plan, not a global minimum-transfer proof.
    public static func suggestions(for book: LedgerBook) throws -> [TransferSuggestion] {
        let balances = try self.balances(for: book)
        var creditors: [(id: UUID, remaining: Int64, index: Int)] = []
        var debtors: [(id: UUID, remaining: Int64, index: Int)] = []
        for (index, member) in book.members.enumerated() {
            let balance = balances[member.id] ?? 0
            if balance > 0 { creditors.append((member.id, balance, index)) }
            if balance < 0 {
                let owed = Int64(0).subtractingReportingOverflow(balance)
                guard !owed.overflow else { throw LedgerError.arithmeticOverflow }
                debtors.append((member.id, owed.partialValue, index))
            }
        }
        creditors.sort { $0.remaining == $1.remaining ? $0.index < $1.index : $0.remaining > $1.remaining }
        debtors.sort { $0.remaining == $1.remaining ? $0.index < $1.index : $0.remaining > $1.remaining }
        var creditorIndex = 0
        var debtorIndex = 0
        var result: [TransferSuggestion] = []
        while creditorIndex < creditors.count && debtorIndex < debtors.count {
            let amount = min(creditors[creditorIndex].remaining, debtors[debtorIndex].remaining)
            guard amount > 0 else { throw LedgerError.invalidData }
            result.append(TransferSuggestion(fromMemberID: debtors[debtorIndex].id,
                                             toMemberID: creditors[creditorIndex].id,
                                             amountCents: amount))
            creditors[creditorIndex].remaining -= amount
            debtors[debtorIndex].remaining -= amount
            if creditors[creditorIndex].remaining == 0 { creditorIndex += 1 }
            if debtors[debtorIndex].remaining == 0 { debtorIndex += 1 }
        }
        guard creditorIndex == creditors.count, debtorIndex == debtors.count else {
            throw LedgerError.invalidData
        }
        return result
    }

    private static func adjust(_ balances: inout [UUID: Int64], memberID: UUID, by amount: Int64) throws {
        guard let current = balances[memberID] else { throw LedgerError.unknownMember }
        let next = current.addingReportingOverflow(amount)
        guard !next.overflow else { throw LedgerError.arithmeticOverflow }
        balances[memberID] = next.partialValue
    }
}
