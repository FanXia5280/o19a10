import SwiftUI
import UIKit
import XCTest
@testable import HeZhang

@MainActor
final class SettlementImageTests: XCTestCase {
    func testSingleAdvanceImagePreservesDirectionAndFullAmount() throws {
        let people = [Member(name: "我", colorIndex: 0), Member(name: "小林", colorIndex: 1)]
        let book = LedgerBook(name: "替朋友先付", members: people, expenses: [
            Expense(title: "代买车票", amountCents: 10_000, payerID: people[0].id,
                    participantIDs: [people[1].id])
        ])
        let suggestions = try SettlementCalculator.suggestions(for: book)
        XCTAssertEqual(suggestions, [TransferSuggestion(fromMemberID: people[1].id,
                                                        toMemberID: people[0].id, amountCents: 10_000)])
        let before = book
        let image = try SettlementImageRenderer.render(book: book, suggestions: suggestions,
                                                       date: Date(timeIntervalSince1970: 1_796_000_000))
        try assertPNG(image)
        XCTAssertEqual(book, before, "Rendering a suggestion must never record payment")
        attach(image, name: "05-single-advance-image")
    }

    func testFiveTransfersAndLongNamesRenderCompleteNaturalHeight() throws {
        let people = (0..<6).map { index in
            Member(name: "\(index)" + String(repeating: "名", count: 23), colorIndex: index)
        }
        let book = LedgerBook(name: String(repeating: "长", count: 40), members: people, expenses: [
            Expense(title: "六人消费", amountCents: 99_999_999, payerID: people[0].id,
                    participantIDs: people.map(\.id))
        ])
        let suggestions = try SettlementCalculator.suggestions(for: book)
        XCTAssertEqual(suggestions.count, 5)
        let date = Date(timeIntervalSince1970: 1_796_000_000)
        let short = try SettlementImageRenderer.render(book: book, suggestions: [suggestions[0]], date: date)
        let full = try SettlementImageRenderer.render(book: book, suggestions: suggestions, date: date)
        try assertPNG(full)
        XCTAssertEqual(full.size.width, short.size.width)
        XCTAssertGreaterThan(full.size.height, short.size.height + 200,
                             "Five transfers must expand the image rather than clip into a fixed height")
        XCTAssertGreaterThan(full.size.height, full.size.width)
        attach(full, name: "06-full-settlement-image")
    }

    func testInvalidOrMissingSuggestionCannotCreateMisleadingImage() {
        let people = [Member(name: "我"), Member(name: "小林", colorIndex: 1)]
        let book = LedgerBook(name: "无欠款", members: people)
        XCTAssertThrowsError(try SettlementImageRenderer.render(book: book, suggestions: []))
        let invalid = TransferSuggestion(fromMemberID: UUID(), toMemberID: people[0].id, amountCents: 100)
        XCTAssertThrowsError(try SettlementImageRenderer.render(book: book, suggestions: [invalid]))
    }

    private func assertPNG(_ image: UIImage, file: StaticString = #filePath, line: UInt = #line) throws {
        let data = try XCTUnwrap(image.pngData(), file: file, line: line)
        XCTAssertEqual(Array(data.prefix(8)), [137, 80, 78, 71, 13, 10, 26, 10], file: file, line: line)
        let decoded = try XCTUnwrap(UIImage(data: data), file: file, line: line)
        let bitmap = try XCTUnwrap(decoded.cgImage, file: file, line: line)
        XCTAssertEqual(bitmap.width, Int(SettlementImageRenderer.canvasWidth * SettlementImageRenderer.renderScale),
                       file: file, line: line)
        XCTAssertGreaterThan(bitmap.height, 200, file: file, line: line)
    }

    private func attach(_ image: UIImage, name: String) {
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
