import Foundation

/// CNY amounts are stored and calculated as integer fen; no floating-point rounding.
public enum Money {
    public static let maximumAmountCents = LedgerLimits.maximumAmountCents

    public static func parse(_ text: String) throws -> Int64 {
        try parse(text, limit: maximumAmountCents, limitError: .amountTooLarge)
    }

    public static func parseSettlement(_ text: String) throws -> Int64 {
        try parse(text, limit: LedgerLimits.maximumSettlementCents, limitError: .settlementTooLarge)
    }

    private static func parse(_ text: String, limit: Int64, limitError: LedgerError) throws -> Int64 {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { throw LedgerError.invalidAmount }
        guard value.utf8.count <= 32 else { throw limitError }
        let pieces = value.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...2).contains(pieces.count),
              !pieces[0].isEmpty,
              pieces[0].utf8.allSatisfy({ (48...57).contains($0) }) else {
            throw LedgerError.invalidAmount
        }
        var fraction: Int64 = 0
        if pieces.count == 2 {
            let digits = pieces[1]
            guard (1...2).contains(digits.utf8.count),
                  digits.utf8.allSatisfy({ (48...57).contains($0) }),
                  let parsedFraction = Int64(digits) else {
                throw LedgerError.invalidAmount
            }
            fraction = digits.utf8.count == 1 ? parsedFraction * 10 : parsedFraction
        }
        guard let whole = Int64(pieces[0]) else { throw limitError }
        let scaled = whole.multipliedReportingOverflow(by: 100)
        guard !scaled.overflow else { throw limitError }
        let result = scaled.partialValue.addingReportingOverflow(fraction)
        guard !result.overflow else { throw limitError }
        guard result.partialValue > 0 else { throw LedgerError.invalidAmount }
        guard result.partialValue <= limit else { throw limitError }
        return result.partialValue
    }

    /// A currency-symbol-free amount, with exactly two fractional digits.
    /// Uses magnitude so even Int64.min can be displayed without abs overflow.
    public static func format(_ cents: Int64) -> String {
        let magnitude = cents.magnitude
        let whole = magnitude / 100
        let fraction = magnitude % 100
        let sign = cents < 0 ? "−" : ""
        return "\(sign)\(whole).\(fraction < 10 ? "0" : "")\(fraction)"
    }

    static func validate(_ cents: Int64) throws {
        guard cents > 0 else { throw LedgerError.invalidAmount }
        guard cents <= maximumAmountCents else { throw LedgerError.amountTooLarge }
    }
}
