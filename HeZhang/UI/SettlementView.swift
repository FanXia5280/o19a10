import SwiftUI

struct SettlementView: View {
    @EnvironmentObject private var store: LedgerStore
    @State private var presentedSheet: SettlementSheet?
    @State private var deleting: Settlement?
    @State private var message: MessageAlert?

    var body: some View {
        ScrollView {
            if let book = store.selectedBook {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 9) {
                        Text("账算清，\n下次还一起。")
                            .font(.system(.largeTitle, design: .rounded, weight: .bold)).tracking(-1)
                        Text(book.name).font(.subheadline).foregroundStyle(Theme.secondary)
                    }
                    if let balances = try? SettlementCalculator.balances(for: book),
                       let suggestions = try? SettlementCalculator.suggestions(for: book) {
                        settlementSummary(book, suggestions: suggestions)
                        if !suggestions.isEmpty {
                            VStack(alignment: .leading, spacing: 16) {
                                SectionTitle(title: "这样转，就清楚了", subtitle: "\(suggestions.count) 笔建议")
                                Button { shareImage(suggestions, book: book) } label: {
                                    Label("分享全部结算", systemImage: "square.and.arrow.up")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity).padding(14)
                                        .foregroundStyle(Theme.accent)
                                        .background(Theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("share-all-settlements")
                                ForEach(suggestions) { item in transferCard(item, book: book) }
                                Text("按所有消费与已记录转账合并计算。请先在线下完成转账，再记录；本 App 不会发起付款。")
                                    .font(.caption).foregroundStyle(Theme.secondary).lineSpacing(4)
                            }
                        }
                        memberBalances(book, balances: balances)
                    } else {
                        EmptyPanel(symbol: "exclamationmark.triangle", title: "暂时无法计算", message: "账本数据需要检查。请先导出备份，不要继续修改。")
                    }
                    if !book.settlements.isEmpty { history(book) }
                }.padding(22).padding(.bottom, 16).frame(maxWidth: 760).frame(maxWidth: .infinity)
            } else {
                EmptyPanel(symbol: "arrow.left.arrow.right", title: "相聚之后，账也轻松", message: "先创建账本、记下一笔消费，\n这里会告诉你谁该转给谁。")
                    .padding(.top, 70)
            }
        }
        .pageBackground().navigationTitle("结算").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { presentedSheet = .books } label: { Image(systemName: "square.stack") }.accessibilityLabel("切换账本")
            }
        }
        .sheet(item: $presentedSheet) { sheet in
            switch sheet {
            case .books:
                BookPickerView()
            case .transfer(let book, let suggestion):
                RecordTransferView(book: book, suggestion: suggestion)
            case .image(let snapshot):
                SettlementShareView(snapshot: snapshot)
            }
        }
        .confirmationDialog("删除这笔已记录转账？删除不会退回实际付款，结算余额会重新计算。", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("删除转账记录", role: .destructive) {
                if let record = deleting, let book = store.selectedBook {
                    do { try store.deleteSettlement(id: record.id, from: book.id) } catch { message = MessageAlert(error) }
                }
                deleting = nil
            }
            Button("取消", role: .cancel) { deleting = nil }
        }
        .alert(item: $message) { Alert(title: Text($0.title), message: Text($0.message), dismissButton: .default(Text("知道了"))) }
    }

    private func settlementSummary(_ book: LedgerBook, suggestions: [TransferSuggestion]) -> some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text(suggestions.isEmpty ? "这一刻，账已平" : "还需要转账").font(.subheadline).foregroundStyle(Theme.secondary)
                Text("¥\(Money.format(book.outstandingCents))")
                    .font(.system(size: 35, weight: .semibold, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                Text(suggestions.isEmpty ? "记账不伤感情，快乐不留尾款。" : "不是新增消费，只是把垫付还清。")
                    .font(.caption).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 4)
            Image(systemName: suggestions.isEmpty ? "checkmark.seal" : "arrow.up.right")
                .font(.system(size: 28, weight: .light)).foregroundStyle(Theme.accent)
                .frame(width: 64, height: 64).nativeGlass(radius: 24)
                .accessibilityHidden(true)
        }.cardSurface(radius: 28)
    }

    private func transferCard(_ item: TransferSuggestion, book: LedgerBook) -> some View {
        VStack(spacing: 18) {
            HStack(spacing: 12) {
                if let from = book.member(item.fromMemberID), let to = book.member(item.toMemberID) {
                    VStack(spacing: 6) { MemberAvatar(member: from); Text(from.name).font(.caption).lineLimit(1) }
                    VStack(spacing: 5) {
                        Text("¥\(Money.format(item.amountCents))")
                            .font(.system(.title3, design: .rounded, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                        HStack(spacing: 0) {
                            Rectangle().frame(height: 1)
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .medium))
                        }.foregroundStyle(Theme.accent.opacity(0.55))
                        Text("转给").font(.caption2).foregroundStyle(Theme.secondary)
                    }.frame(maxWidth: .infinity)
                    VStack(spacing: 6) { MemberAvatar(member: to); Text(to.name).font(.caption).lineLimit(1) }
                }
            }
            HStack(spacing: 10) {
                Button { presentedSheet = .transfer(book: book, suggestion: item) } label: {
                    Label("记录已转账", systemImage: "checkmark")
                        .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(13)
                        .foregroundStyle(Theme.accent)
                        .background(Theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 15))
                }.buttonStyle(.plain).disabled(store.recoveryRequired)
                    .accessibilityIdentifier("record-transfer-\(item.id)")
                Button { shareImage([item], book: book) } label: {
                    Label("分享图片", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(13)
                        .foregroundStyle(Theme.accent)
                        .background(Theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 15))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("分享这笔结算建议图片")
                .accessibilityIdentifier("share-transfer")
            }
        }.cardSurface()
    }

    private func shareImage(_ suggestions: [TransferSuggestion], book: LedgerBook) {
        do {
            // Capture only the names, directions, amounts and date needed for the image.
            // Opening, cancelling or completing a share never writes a settlement.
            presentedSheet = .image(try SettlementShareSnapshot(book: book, suggestions: suggestions))
        } catch { message = MessageAlert(error, title: "无法生成结算图片") }
    }

    private enum SettlementSheet: Identifiable {
        case books
        case transfer(book: LedgerBook, suggestion: TransferSuggestion)
        case image(SettlementShareSnapshot)

        var id: String {
            switch self {
            case .books: return "books"
            case .transfer(let book, let suggestion): return "transfer:\(book.id):\(suggestion.id)"
            case .image(let snapshot): return "image:\(snapshot.id)"
            }
        }
    }

    private func memberBalances(_ book: LedgerBook, balances: [UUID: Int64]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle(title: "每个人的余额")
            VStack(spacing: 18) {
                ForEach(book.members) { member in
                    let balance = balances[member.id] ?? 0
                    HStack(spacing: 12) {
                        MemberAvatar(member: member, size: 38)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(member.name).font(.subheadline.weight(.medium))
                            let paid = book.expenses.filter { $0.payerID == member.id }.reduce(Int64(0)) { $0 + $1.amountCents }
                            Text("累计垫付 ¥\(Money.format(paid))").font(.caption2).foregroundStyle(Theme.secondary)
                        }
                        Spacer(minLength: 5)
                        VStack(alignment: .trailing, spacing: 4) {
                            Text(balance == 0 ? "已结清" : "¥\(Money.format(balance < 0 ? -balance : balance))")
                                .font(.system(.subheadline, design: .rounded, weight: .semibold)).monospacedDigit()
                            if balance != 0 { Text(balance > 0 ? "还应收" : "还应付").font(.caption2).foregroundStyle(Theme.secondary) }
                        }.foregroundStyle(balance > 0 ? Theme.accent : .primary)
                    }
                }
            }.cardSurface()
        }
    }

    private func history(_ book: LedgerBook) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle(title: "已经转过的账", subtitle: "\(book.settlements.count) 笔")
            VStack(spacing: 16) {
                ForEach(book.settlements.sorted { $0.date > $1.date }) { record in
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.circle").foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("\(book.member(record.fromMemberID)?.name ?? "未知") → \(book.member(record.toMemberID)?.name ?? "未知")")
                                .font(.subheadline.weight(.medium))
                            Text(record.date.formatted(date: .abbreviated, time: .omitted)).font(.caption2).foregroundStyle(Theme.secondary)
                        }
                        Spacer()
                        Text("¥\(Money.format(record.amountCents))").font(.system(.subheadline, design: .rounded, weight: .medium))
                        Button { deleting = record } label: { Image(systemName: "ellipsis").padding(5) }
                            .disabled(store.recoveryRequired).accessibilityLabel("删除此转账记录")
                    }
                }
            }.cardSurface()
        }
    }
}

private struct RecordTransferView: View {
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.dismiss) private var dismiss
    let book: LedgerBook
    let suggestion: TransferSuggestion
    @State private var amount: String
    @State private var date = Date()
    @State private var message: MessageAlert?

    init(book: LedgerBook, suggestion: TransferSuggestion) {
        self.book = book
        self.suggestion = suggestion
        _amount = State(initialValue: Money.format(suggestion.amountCents).replacingOccurrences(of: ",", with: ""))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("付款人", value: book.member(suggestion.fromMemberID)?.name ?? "未知")
                    LabeledContent("收款人", value: book.member(suggestion.toMemberID)?.name ?? "未知")
                    HStack {
                        Text("已转金额 ¥")
                        TextField("0.00", text: $amount).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("transfer-amount")
                    }
                    DatePicker("实际转账日期", selection: $date, in: ...Date(), displayedComponents: .date)
                } header: { Text("记录一笔真实发生的转账") } footer: { Text("本次建议 ¥\(Money.format(suggestion.amountCents))，也可以只记录一部分。记录不会发起支付，请确认对方已经收到。") }
            }
            .scrollContentBackground(.hidden).pageBackground()
            .navigationTitle("记录转账").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("记录") { save() }
                        .disabled((try? Money.parseSettlement(amount)) == nil || store.recoveryRequired)
                        .accessibilityLabel("确认已在线下转账")
                        .accessibilityIdentifier("confirm-transfer")
                }
            }
            .alert(item: $message) { Alert(title: Text($0.title), message: Text($0.message), dismissButton: .default(Text("知道了"))) }
        }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }

    private func save() {
        do {
            let cents = try Money.parseSettlement(amount)
            guard cents <= suggestion.amountCents else {
                message = MessageAlert(title: "金额超过建议", message: "这笔最多记录 ¥\(Money.format(suggestion.amountCents))，请核对后再保存。")
                return
            }
            try store.addSettlement(Settlement(fromMemberID: suggestion.fromMemberID, toMemberID: suggestion.toMemberID, amountCents: cents, date: date), to: book.id)
            dismiss()
        } catch { message = MessageAlert(error) }
    }
}
