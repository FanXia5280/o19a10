import SwiftUI
import UIKit

/// A privacy-limited, immutable snapshot. Expenses, notes, categories and history
/// are deliberately not retained by the renderer or passed to the share sheet.
struct SettlementShareSnapshot: Identifiable {
    static let disclaimer = "仅为转账建议，实际付款后在合账记录；图片分享不会记录付款"

    let id = UUID()
    let bookName: String
    let dateText: String
    let transfers: [SettlementShareTransfer]

    init(book: LedgerBook, suggestions: [TransferSuggestion], date: Date = Date()) throws {
        guard !suggestions.isEmpty else { throw SettlementImageError.noSuggestions }
        bookName = book.name
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy年M月d日"
        dateText = formatter.string(from: date)
        transfers = try suggestions.map { suggestion in
            guard suggestion.amountCents > 0,
                  suggestion.fromMemberID != suggestion.toMemberID,
                  let payer = book.member(suggestion.fromMemberID),
                  let recipient = book.member(suggestion.toMemberID) else {
                throw SettlementImageError.invalidSuggestion
            }
            return SettlementShareTransfer(id: suggestion.id, payerName: payer.name,
                                           recipientName: recipient.name,
                                           amountCents: suggestion.amountCents)
        }
    }

    var accessibilitySummary: String {
        let directions = transfers.map { "\($0.payerName)转给\($0.recipientName)，人民币\(Money.format($0.amountCents))元" }
        return ([bookName, "建议日期\(dateText)"] + directions + [Self.disclaimer]).joined(separator: "。")
    }
}

struct SettlementShareTransfer: Identifiable {
    let id: String
    let payerName: String
    let recipientName: String
    let amountCents: Int64
}

enum SettlementImageError: LocalizedError {
    case noSuggestions
    case invalidSuggestion
    case renderingFailed
    case encodingFailed

    var errorDescription: String? {
        switch self {
        case .noSuggestions: return "账本目前没有需要分享的结算建议。"
        case .invalidSuggestion: return "这笔建议的成员或金额需要检查，请返回结算页后重试。"
        case .renderingFailed: return "暂时无法生成图片，请重试。"
        case .encodingFailed: return "暂时无法导出 PNG，请重试。"
        }
    }
}

/// Kept internal so app-hosted tests can render both one suggestion and a full
/// six-member plan. No screen geometry, scroll view or fixed height is involved.
@MainActor
enum SettlementImageRenderer {
    static let canvasWidth: CGFloat = 420
    static let renderScale: CGFloat = 2

    static func render(book: LedgerBook, suggestions: [TransferSuggestion], date: Date = Date()) throws -> UIImage {
        try render(snapshot: SettlementShareSnapshot(book: book, suggestions: suggestions, date: date))
    }

    static func render(snapshot: SettlementShareSnapshot) throws -> UIImage {
        let content = SettlementShareCard(snapshot: snapshot)
            .frame(width: canvasWidth)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.colorScheme, .light)
            .environment(\.dynamicTypeSize, .large)
            .environment(\.locale, Locale(identifier: "zh_CN"))
            .environment(\.layoutDirection, .leftToRight)
        let renderer = ImageRenderer(content: content)
        // A width-only proposal lets every name, suggestion and the final
        // disclaimer contribute its complete intrinsic height to the PNG.
        renderer.proposedSize = ProposedViewSize(width: canvasWidth, height: nil)
        renderer.scale = renderScale
        renderer.isOpaque = true
        guard let image = renderer.uiImage,
              image.size.width > 0, image.size.height > 0 else {
            throw SettlementImageError.renderingFailed
        }
        return image
    }
}

/// Uses opaque vector surfaces and text instead of material effects, which also
/// keeps offscreen ImageRenderer output clear on every supported iOS version.
struct SettlementShareCard: View {
    let snapshot: SettlementShareSnapshot

    private let secondary = Color(hex: 0x697269)

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .center) {
                HStack(spacing: 9) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.system(size: 20, weight: .medium))
                    Text("合账").font(.system(size: 20, weight: .bold, design: .rounded))
                }
                Spacer(minLength: 12)
                Text("结算建议")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 13).padding(.vertical, 8)
                    .background(Theme.lime.opacity(0.55), in: Capsule())
            }
            .foregroundStyle(Theme.ink)

            VStack(alignment: .leading, spacing: 10) {
                Text(snapshot.bookName)
                    .font(.system(size: 29, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("建议日期  \(snapshot.dateText)")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(secondary)
                Text("\(snapshot.transfers.count) 笔建议 · 把垫付还清，把快乐留下。")
                    .font(.system(size: 13))
                    .foregroundStyle(secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 14) {
                ForEach(Array(snapshot.transfers.enumerated()), id: \.element.id) { index, transfer in
                    transferCard(transfer, index: index)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: "info.circle")
                    Text("请在实际付款后记录")
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.ink)
                Text(SettlementShareSnapshot.disclaimer)
                    .font(.system(size: 13))
                    .foregroundStyle(secondary)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(17)
            .background(Color.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .padding(.horizontal, 28)
        .padding(.top, 30)
        .padding(.bottom, 34)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: 0xF6F7F2))
    }

    private func transferCard(_ transfer: SettlementShareTransfer, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 8) {
                Text(String(format: "%02d", index + 1))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 29, height: 29)
                    .background(Theme.lime.opacity(0.65), in: Circle())
                Text("待转账建议")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(secondary)
            }

            HStack(alignment: .top, spacing: 12) {
                memberName(transfer.payerName, role: "付款人")
                Image(systemName: "arrow.right")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color(hex: 0x54815B))
                    .padding(.top, 28)
                memberName(transfer.recipientName, role: "收款人")
            }

            Rectangle().fill(Color(hex: 0xE7ECE3)).frame(height: 1)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("CNY")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(secondary)
                Text("¥\(Money.format(transfer.amountCents))")
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous)
            .strokeBorder(Color(hex: 0xE5EBDD), lineWidth: 1))
    }

    private func memberName(_ name: String, role: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(role).font(.system(size: 11)).foregroundStyle(secondary)
            Text(name)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SettlementShareView: View {
    @Environment(\.dismiss) private var dismiss
    let snapshot: SettlementShareSnapshot
    @State private var rendered: SettlementRenderedPNG?
    @State private var failure: String?
    @State private var attempt = 0
    @State private var sharedFile: LedgerSharedFile?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    Text("只分享结算，不分享账单")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                    Text("图片仅包含账本名、结算双方、金额和建议日期；不包含消费明细或备注。")
                        .font(.subheadline).foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let rendered {
                        Image(uiImage: rendered.image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity)
                            .accessibilityLabel("结算建议图片")
                            .accessibilityValue(snapshot.accessibilitySummary)
                            .accessibilityIdentifier("preview-image")
                    } else if let failure {
                        VStack(spacing: 14) {
                            Image(systemName: "exclamationmark.triangle")
                                .font(.title2).foregroundStyle(Theme.accent)
                            Text("图片暂时生成失败").font(.headline)
                            Text(failure).font(.subheadline).foregroundStyle(Theme.secondary)
                                .multilineTextAlignment(.center)
                            Button("重新生成") { attempt += 1 }
                                .buttonStyle(.bordered)
                                .accessibilityIdentifier("retry-settlement-image")
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 38)
                    } else {
                        ProgressView("正在生成 PNG…")
                            .frame(maxWidth: .infinity).padding(.vertical, 50)
                            .accessibilityIdentifier("generating-settlement-image")
                    }
                }
                .padding(20)
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
            }
            .pageBackground()
            .navigationTitle("结算图片预览")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                        .disabled(sharedFile != nil)
                        .accessibilityIdentifier("close-settlement-preview")
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let rendered {
                    Button {
                        // This sheet is owned by the preview, not SettlementView's
                        // record/book route. Completion and cancellation are read-only.
                        sharedFile = LedgerSharedFile(url: rendered.file.url)
                    } label: {
                        Label("分享图片", systemImage: "square.and.arrow.up")
                            .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                            .foregroundStyle(Theme.background)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(Theme.accent)
                    .accessibilityIdentifier("share-settlement-image")
                    .padding(.horizontal, 20).padding(.vertical, 12)
                    .frame(maxWidth: 600)
                    .frame(maxWidth: .infinity)
                    .background(.ultraThinMaterial)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(sharedFile != nil)
        .sheet(item: $sharedFile) { file in LedgerShareSheet(url: file.url) }
        .task(id: attempt) { await generateImage() }
    }

    @MainActor
    private func generateImage() async {
        // Returning from a presented activity must keep the same PNG alive.
        guard rendered == nil else { return }
        failure = nil
        // Let the progress state render before doing the small, main-actor-only
        // SwiftUI render. Cancelling the preview does not persist anything.
        await Task.yield()
        guard !Task.isCancelled else { return }
        do {
            let image = try SettlementImageRenderer.render(snapshot: snapshot)
            guard let data = image.pngData() else { throw SettlementImageError.encodingFailed }
            let file = try SettlementTemporaryPNG(data: data)
            guard !Task.isCancelled else { return }
            rendered = SettlementRenderedPNG(image: image, file: file)
        } catch {
            guard !Task.isCancelled else { return }
            failure = error.localizedDescription
        }
    }
}

private struct SettlementRenderedPNG {
    let image: UIImage
    let file: SettlementTemporaryPNG
}

/// Retained for the whole preview (including its nested activity sheet). Closing
/// the preview releases the file; failed or cancelled renders also clean up.
private final class SettlementTemporaryPNG {
    let url: URL
    private let directory: URL

    init(data: Data) throws {
        let manager = FileManager.default
        directory = manager.temporaryDirectory
            .appendingPathComponent("HeZhangSettlementShares", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        url = directory.appendingPathComponent("合账-结算建议.png")
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        do {
            try data.write(to: url, options: .atomic)
            try manager.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                      ofItemAtPath: url.path)
        } catch {
            try? manager.removeItem(at: directory)
            throw error
        }
    }

    deinit { try? FileManager.default.removeItem(at: directory) }
}
