import SwiftUI
import UIKit

/// An immutable projection of the entire book, independent of home-page filters.
/// Notes never enter this projection or the exported files.
struct LedgerImageSnapshot {
    let bookName: String
    let dateText: String
    let isDemo: Bool
    let totalCents: Int64
    let blocks: [LedgerImageBlock]

    init(book: LedgerBook, date: Date = Date()) throws {
        try LedgerValidation.book(book)
        bookName = book.name
        isDemo = book.isDemo
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy年M月d日"
        dateText = formatter.string(from: date)
        let balances = try SettlementCalculator.balances(for: book)
        totalCents = book.expenses.reduce(0) { $0 + $1.amountCents }
        var paid = Dictionary(uniqueKeysWithValues: book.members.map { ($0.id, Int64(0)) })
        var borne = paid
        var expenseBlocks: [LedgerImageBlock] = []
        for expense in book.sortedExpenses {
            let participants = book.members.filter { expense.participantIDs.contains($0.id) }
            let shares = try SplitCalculator.shares(amountCents: expense.amountCents, participants: participants.map(\.id))
            paid[expense.payerID, default: 0] += expense.amountCents
            var lines: [LedgerImageLine] = [
                .init("\(formatter.string(from: expense.date)) · \(expense.category.title)", .caption),
                .init(expense.title, .title),
                .init("¥\(Money.format(expense.amountCents))", .amount),
                .init("付款人  \(book.member(expense.payerID)?.name ?? "")", .body),
                .init(participants.count == 1 ? "一人全额承担" : "\(participants.count) 人 AA · 精确到分", .caption)
            ]
            for member in participants {
                let cents = shares[member.id] ?? 0
                borne[member.id, default: 0] += cents
                lines.append(.init("\(member.name)  ¥\(Money.format(cents))", .body))
            }
            expenseBlocks.append(.init(id: "expense-\(expense.id.uuidString)", kind: .card, lines: lines))
        }
        let outstanding = balances.values.filter { $0 > 0 }.reduce(0, +)
        var result: [LedgerImageBlock] = [
            .init(id: "overview", kind: .summary, lines: [
                .init("这本账，一共花了", .caption), .init("¥\(Money.format(totalCents))", .largeAmount),
                .init("\(book.members.count) 位成员 · \(book.expenses.count) 笔消费 · \(book.settlements.count) 笔已转账", .body),
                .init(outstanding == 0 ? "账目已平，快乐继续" : "当前待结算  ¥\(Money.format(outstanding))", .body)
            ]),
            .init(id: "member-heading", kind: .heading, lines: [.init("成员汇总", .title)])
        ]
        for member in book.members {
            let balance = balances[member.id] ?? 0
            let status = balance > 0 ? "应收 ¥\(Money.format(balance))" : balance < 0 ? "应付 ¥\(Money.format(-balance))" : "已平账"
            result.append(.init(id: "member-\(member.id.uuidString)", kind: .card, lines: [
                .init(member.name, .title),
                .init("垫付 ¥\(Money.format(paid[member.id] ?? 0)) · 承担 ¥\(Money.format(borne[member.id] ?? 0))", .body),
                .init(status, .caption)
            ]))
        }
        result.append(.init(id: "expense-heading", kind: .heading, lines: [.init("消费明细 · \(book.expenses.count) 笔", .title)]))
        if expenseBlocks.isEmpty {
            result.append(.init(id: "empty-expenses", kind: .card, lines: [.init("还没有消费记录", .body)]))
        } else { result.append(contentsOf: expenseBlocks) }
        result.append(.init(id: "settlement-heading", kind: .heading, lines: [.init("已记录转账 · \(book.settlements.count) 笔", .title)]))
        let records = book.settlements.sorted { $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date > $1.date }
        for record in records {
            result.append(.init(id: "settlement-\(record.id.uuidString)", kind: .card, lines: [
                .init(formatter.string(from: record.date), .caption),
                .init("\(book.member(record.fromMemberID)?.name ?? "") → \(book.member(record.toMemberID)?.name ?? "")", .title),
                .init("¥\(Money.format(record.amountCents))", .amount), .init("已记录转账", .caption)
            ]))
        }
        if records.isEmpty { result.append(.init(id: "empty-settlements", kind: .card, lines: [.init("还没有已记录转账", .body)])) }
        blocks = result
    }
}

struct LedgerImageLine {
    enum Style { case caption, body, title, amount, largeAmount }
    let text: String
    let style: Style
    init(_ text: String, _ style: Style) { self.text = text; self.style = style }
}

struct LedgerImageBlock: Identifiable {
    enum Kind { case summary, heading, card }
    let id: String
    let kind: Kind
    let lines: [LedgerImageLine]
    var text: String { lines.map(\.text).joined(separator: "。") }
}

struct LedgerImagePage: Identifiable {
    let id: Int
    let blocks: [LedgerImageBlock]
    let height: CGFloat
    var text: String { blocks.map(\.text).joined(separator: "。") }
}

enum LedgerImageError: LocalizedError {
    case renderingFailed
    case recordTooTall
    var errorDescription: String? {
        switch self {
        case .renderingFailed: return "账本图片暂时生成失败，请重试。"
        case .recordTooTall: return "这笔记录的内容过长，暂时无法生成图片。请检查记录后重试。"
        }
    }
}

/// Measures and draws the same text with UIKit. A whole record stays on one page;
/// both the page height and the live bitmap count remain bounded for large books.
@MainActor
enum LedgerImageRenderer {
    static let width: CGFloat = 420
    static let scale: CGFloat = 3
    static let maximumHeight: CGFloat = 2000
    private static let margin: CGFloat = 26
    private static let gap: CGFloat = 12
    private static let footer: CGFloat = 70
    private static let ink = UIColor(red: 0.098, green: 0.208, blue: 0.137, alpha: 1)
    private static let secondary = UIColor(red: 0.412, green: 0.447, blue: 0.412, alpha: 1)
    private static let background = UIColor(red: 0.965, green: 0.969, blue: 0.949, alpha: 1)
    private static let lime = UIColor(red: 0.788, green: 0.961, blue: 0.541, alpha: 1)

    static func pages(for snapshot: LedgerImageSnapshot) async throws -> [LedgerImagePage] {
        let header = headerHeight(snapshot)
        var pages: [LedgerImagePage] = []
        var blocks: [LedgerImageBlock] = []
        var used = header
        for (index, block) in snapshot.blocks.enumerated() {
            if index % 64 == 0 { await Task.yield(); try Task.checkCancellation() }
            let height = blockHeight(block)
            guard header + height + gap + footer <= maximumHeight else { throw LedgerImageError.recordTooTall }
            if !blocks.isEmpty && used + height + gap + footer > maximumHeight {
                pages.append(.init(id: pages.count, blocks: blocks, height: ceil(used + footer)))
                blocks = []; used = header
            }
            blocks.append(block); used += height + gap
        }
        if !blocks.isEmpty { pages.append(.init(id: pages.count, blocks: blocks, height: ceil(used + footer))) }
        return pages
    }

    static func render(snapshot: LedgerImageSnapshot, page: LedgerImagePage, totalPages: Int) throws -> UIImage {
        guard page.height > 0, page.height <= maximumHeight, totalPages > 0 else { throw LedgerImageError.renderingFailed }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale; format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: page.height), format: format)
        return renderer.image { context in
            background.setFill(); context.fill(CGRect(x: 0, y: 0, width: width, height: page.height))
            var y = margin
            y += draw(.init(snapshot.isDemo ? "合账 · 账本明细 · 演示" : "合账 · 账本明细", .caption), x: margin, y: y, width: width - margin * 2) + 12
            y += draw(.init(snapshot.bookName, .title), x: margin, y: y, width: width - margin * 2) + 8
            y += draw(.init("导出日期  \(snapshot.dateText)", .caption), x: margin, y: y, width: width - margin * 2) + 22
            for block in page.blocks {
                let height = blockHeight(block)
                let padding: CGFloat = block.kind == .heading ? 0 : 18
                if block.kind != .heading {
                    (block.kind == .summary ? lime : UIColor.white).setFill()
                    UIBezierPath(roundedRect: CGRect(x: margin, y: y, width: width - margin * 2, height: height), cornerRadius: 21).fill()
                }
                var lineY = y + padding
                for (index, line) in block.lines.enumerated() {
                    if index > 0 { lineY += 8 }
                    lineY += draw(line, x: margin + padding, y: lineY, width: width - (margin + padding) * 2)
                }
                y += height + gap
            }
            y += 8
            y += draw(.init("第 \(page.id + 1) / \(totalPages) 张 · 全部账本记录，不含备注", .caption), x: margin, y: y, width: width - margin * 2) + 7
            _ = draw(.init("仅供核对 · 分享不会改变账目或记录付款", .caption), x: margin, y: y, width: width - margin * 2)
        }
    }

    private static func headerHeight(_ snapshot: LedgerImageSnapshot) -> CGFloat {
        margin + textHeight(.init("合账 · 账本明细 · 演示", .caption), width: width - margin * 2) + 12
            + textHeight(.init(snapshot.bookName, .title), width: width - margin * 2) + 8
            + textHeight(.init("导出日期  \(snapshot.dateText)", .caption), width: width - margin * 2) + 22
    }
    private static func blockHeight(_ block: LedgerImageBlock) -> CGFloat {
        let padding: CGFloat = block.kind == .heading ? 0 : 18
        return padding * 2 + block.lines.reduce(CGFloat(0)) { $0 + textHeight($1, width: width - (margin + padding) * 2) }
            + CGFloat(max(0, block.lines.count - 1)) * 8
    }
    private static func attributes(_ line: LedgerImageLine) -> [NSAttributedString.Key: Any] {
        let size: CGFloat
        let weight: UIFont.Weight
        switch line.style {
        case .caption: size = 12; weight = .medium
        case .body: size = 14; weight = .regular
        case .title: size = 21; weight = .semibold
        case .amount: size = 26; weight = .semibold
        case .largeAmount: size = 36; weight = .semibold
        }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping; paragraph.lineSpacing = 4
        return [.font: UIFont.systemFont(ofSize: size, weight: weight),
                .foregroundColor: line.style == .caption ? secondary : ink,
                .paragraphStyle: paragraph]
    }
    private static func textHeight(_ line: LedgerImageLine, width: CGFloat) -> CGFloat {
        ceil((line.text as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
             options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes(line), context: nil).height)
    }
    @discardableResult
    private static func draw(_ line: LedgerImageLine, x: CGFloat, y: CGFloat, width: CGFloat) -> CGFloat {
        let height = textHeight(line, width: width)
        (line.text as NSString).draw(with: CGRect(x: x, y: y, width: width, height: height),
                                    options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes(line), context: nil)
        return height
    }
}

/// Disk-backed output; a preview holds only its currently displayed bitmap.
/// The activity route also retains this object until the system sheet disappears.
private final class LedgerImageFiles {
    let directory: URL
    private(set) var urls: [URL] = []
    init() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("HeZhangLedgerImages", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }
    func append(_ data: Data, page: Int) throws {
        let url = directory.appendingPathComponent(String(format: "合账-账本-%03d.png", page + 1))
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url.path)
        urls.append(url)
    }
    deinit { try? FileManager.default.removeItem(at: directory) }
}

@MainActor
struct LedgerShareView: View {
    @Environment(\.dismiss) private var dismiss
    let book: LedgerBook
    @State private var snapshot: LedgerImageSnapshot?
    @State private var pages: [LedgerImagePage] = []
    @State private var files: LedgerImageFiles?
    @State private var image: UIImage?
    @State private var index = 0
    @State private var completed = 0
    @State private var total = 0
    @State private var failure: String?
    @State private var attempt = 0
    @State private var share: LedgerImageActivity?

    var body: some View {
        NavigationStack {
            previewContent
                .pageBackground()
                .navigationTitle("账本图片预览").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("完成") { dismiss() }
                            .disabled(share != nil)
                            .accessibilityIdentifier("close-ledger-preview")
                    }
                }
                .safeAreaInset(edge: .bottom) { sharingControls }
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .interactiveDismissDisabled(share != nil)
        .sheet(item: $share, onDismiss: { share = nil }) { route in
            LedgerImagesActivitySheet(files: route.files) { share = nil }
        }
        .task(id: attempt) { await generate() }
    }

    private var previewContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                Text("整本账，也能分享").font(.system(.title3, design: .rounded, weight: .bold))
                Text("包含总消费、成员汇总、全部消费明细和已记录转账，不包含备注。分享前请核对图片中的姓名和账目。")
                    .font(.subheadline).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
                previewImage
            }.padding(20).frame(maxWidth: 600).frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var previewImage: some View {
        if let image, let snapshot, pages.indices.contains(index) {
            Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity)
                .accessibilityLabel("账本分享图片，第 \(index + 1) 张，共 \(pages.count) 张")
                .accessibilityValue(snapshot.bookName + "。总消费人民币" + Money.format(snapshot.totalCents) + "元。" + pages[index].text)
                .accessibilityIdentifier("ledger-image-preview")
        } else if let failure {
            VStack(spacing: 12) {
                Text(failure).font(.subheadline).foregroundStyle(Theme.secondary)
                Button("重新生成") { attempt += 1 }.buttonStyle(.bordered)
            }.frame(maxWidth: .infinity).padding(.vertical, 40)
        } else {
            VStack(spacing: 12) {
                if total > 0 { ProgressView(value: Double(completed), total: Double(total)) }
                else { ProgressView() }
                Text(total > 0 ? "正在生成第 \(min(completed + 1, total)) / \(total) 张…" : "正在整理账本…")
                    .font(.subheadline).foregroundStyle(Theme.secondary)
            }.frame(maxWidth: .infinity).padding(.vertical, 40)
        }
    }

    @ViewBuilder
    private var sharingControls: some View {
        if let files, image != nil {
            VStack(spacing: 12) {
                if pages.count > 1 {
                    HStack {
                        Button("上一张") { selectPage(index - 1) }.disabled(index == 0)
                        Spacer()
                        Text("\(index + 1) / \(pages.count)").font(.subheadline.monospacedDigit())
                        Spacer()
                        Button("下一张") { selectPage(index + 1) }.disabled(index == pages.count - 1)
                            .accessibilityIdentifier("ledger-share-next-page")
                    }.font(.subheadline)
                }
                Button { share = LedgerImageActivity(files: files) } label: {
                    Label(pages.count > 1 ? "分享全部图片" : "分享图片", systemImage: "square.and.arrow.up")
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent).controlSize(.large).tint(Theme.accent)
                .accessibilityIdentifier("share-ledger-image")
            }.padding(.horizontal, 20).padding(.vertical, 12).frame(maxWidth: 600)
                .frame(maxWidth: .infinity).background(.ultraThinMaterial)
        }
    }

    private func selectPage(_ value: Int) {
        guard let files, files.urls.indices.contains(value), let decoded = UIImage(contentsOfFile: files.urls[value].path) else { return }
        index = value; image = decoded
    }
    private func generate() async {
        guard files == nil else { return }
        failure = nil; image = nil; completed = 0; total = 0
        do {
            await Task.yield(); try Task.checkCancellation()
            let snapshot = try LedgerImageSnapshot(book: book)
            let pages = try await LedgerImageRenderer.pages(for: snapshot)
            let output = try LedgerImageFiles()
            total = pages.count
            for page in pages {
                await Task.yield(); try Task.checkCancellation()
                try autoreleasepool {
                    let rendered = try LedgerImageRenderer.render(snapshot: snapshot, page: page, totalPages: pages.count)
                    guard let data = rendered.pngData() else { throw LedgerImageError.renderingFailed }
                    try output.append(data, page: page.id)
                }
                completed += 1
            }
            try Task.checkCancellation()
            guard let first = output.urls.first, let decoded = UIImage(contentsOfFile: first.path) else { throw LedgerImageError.renderingFailed }
            self.snapshot = snapshot; self.pages = pages; self.files = output; index = 0; image = decoded
        } catch is CancellationError {
            // The local output object cleans up every page written before closing.
        } catch { failure = error.localizedDescription }
    }
}

private struct LedgerImageActivity: Identifiable {
    let id = UUID()
    let files: LedgerImageFiles
}

private struct LedgerImagesActivitySheet: UIViewControllerRepresentable {
    let files: LedgerImageFiles
    let onComplete: () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: files.urls, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in
            DispatchQueue.main.async { onComplete() }
        }
        if let popover = controller.popoverPresentationController {
            popover.sourceView = controller.view
            popover.sourceRect = CGRect(x: 1, y: 1, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        return controller
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
