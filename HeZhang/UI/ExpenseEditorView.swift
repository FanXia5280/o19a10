import SwiftUI

struct ExpenseEditorView: View {
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.dismiss) private var dismiss
    let book: LedgerBook
    let existing: Expense?
    @State private var title: String
    @State private var amount: String
    @State private var payerID: UUID
    @State private var participantIDs: Set<UUID>
    @State private var responsibilityMode: ResponsibilityMode
    @State private var category: ExpenseCategory
    @State private var date: Date
    @State private var note: String
    @State private var message: MessageAlert?
    @FocusState private var focused: Field?
    private enum Field { case amount, title, note }
    private enum ResponsibilityMode: Equatable { case shared, single }

    init(book: LedgerBook, existing: Expense? = nil) {
        self.book = book
        self.existing = existing
        _title = State(initialValue: existing?.title ?? "")
        _amount = State(initialValue: existing.map { Money.format($0.amountCents).replacingOccurrences(of: ",", with: "") } ?? "")
        _payerID = State(initialValue: existing?.payerID ?? book.members.first?.id ?? UUID())
        _participantIDs = State(initialValue: Set(existing?.participantIDs ?? book.members.map(\.id)))
        _responsibilityMode = State(initialValue: existing?.participantIDs.count == 1 ? .single : .shared)
        _category = State(initialValue: existing?.category ?? .food)
        _date = State(initialValue: existing?.date ?? Date())
        _note = State(initialValue: existing?.note ?? "")
    }

    private var orderedIDs: [UUID] { book.members.map(\.id).filter { participantIDs.contains($0) } }
    private var shares: [UUID: Int64] {
        guard let cents = try? Money.parse(amount) else { return [:] }
        return (try? SplitCalculator.shares(amountCents: cents, participants: orderedIDs)) ?? [:]
    }
    private var hasValidParticipants: Bool {
        if responsibilityMode == .single { return orderedIDs.count == LedgerLimits.minimumParticipants }
        return (2...LedgerLimits.maximumParticipants).contains(orderedIDs.count)
    }
    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (try? Money.parse(amount)) != nil && hasValidParticipants && !store.recoveryRequired
    }
    private var responsibilitySummary: String {
        guard responsibilityMode == .single, orderedIDs.count == 1, let participantID = orderedIDs.first,
              let participant = book.members.first(where: { $0.id == participantID }),
              let payer = book.members.first(where: { $0.id == payerID }) else {
            return "多人 AA 请选择至少 2 位承担者。付款人也可以不参与承担。"
        }
        if participantID == payerID { return "\(payer.name)自己付款、自己承担全额，不产生应收应付。" }
        let fullAmount = (try? Money.parse(amount)).map { "¥\(Money.format($0))" } ?? "全额"
        return "\(payer.name)先付，\(participant.name)承担全额；本笔记为\(participant.name) → \(payer.name) \(fullAmount)。"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    amountCard
                    VStack(alignment: .leading, spacing: 15) {
                        SectionTitle(title: "这笔花在哪里？")
                        TextField("例如：周末一起吃火锅", text: $title)
                            .accessibilityIdentifier("expense-title")
                            .focused($focused, equals: .title)
                            .font(.headline).padding(17)
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
                            .onChange(of: title) { _, value in if value.count > 60 { title = String(value.prefix(60)) } }
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            ForEach(ExpenseCategory.allCases, id: \.self) { item in
                                Button { category = item } label: {
                                    HStack(spacing: 7) {
                                        Image(systemName: item.symbol)
                                        Text(item.title)
                                    }.font(.caption.weight(.medium)).frame(maxWidth: .infinity).padding(.vertical, 14)
                                        .foregroundStyle(category == item ? Theme.ink : Theme.secondary)
                                        .background(category == item ? Theme.lime : Theme.card, in: RoundedRectangle(cornerRadius: 15))
                                }.buttonStyle(.plain).accessibilityAddTraits(category == item ? .isSelected : [])
                            }
                        }
                    }
                    modePicker
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "谁先付款", subtitle: "只能选择一位")
                        memberGrid(payer: true)
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: responsibilityMode == .single ? "谁承担全额" : "一起分摊的人")
                        Text("已选 \(orderedIDs.count) / \(book.members.count) 人")
                            .font(.caption).foregroundStyle(Theme.secondary)
                            .accessibilityIdentifier("expense-participant-count")
                        memberGrid(payer: false)
                        HStack(alignment: .top, spacing: 7) {
                            Image(systemName: "info.circle")
                            Text(responsibilitySummary)
                                .accessibilityIdentifier("expense-responsibility-summary")
                        }.font(.caption).foregroundStyle(Theme.secondary)
                    }
                    if !shares.isEmpty { sharePreview }
                    VStack(spacing: 0) {
                        DatePicker("发生日期", selection: $date, in: ...Date(), displayedComponents: .date)
                            .font(.subheadline).padding(17)
                        Divider().padding(.horizontal, 17)
                        TextField("备注（可选）", text: $note, axis: .vertical)
                            .focused($focused, equals: .note).lineLimit(2...4)
                            .font(.subheadline).padding(17)
                            .onChange(of: note) { _, value in if value.count > 500 { note = String(value.prefix(500)) } }
                    }.background(Theme.card, in: RoundedRectangle(cornerRadius: 22))
                }.padding(22).frame(maxWidth: 760).frame(maxWidth: .infinity)
            }
            .pageBackground()
            .navigationTitle(existing == nil ? "记下这一笔" : "编辑账单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { focused = nil }
                        .accessibilityIdentifier("dismiss-expense-keyboard")
                }
            }
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: existing == nil ? "保存账单" : "保存修改", symbol: "checkmark") { save() }
                    .accessibilityIdentifier("save-expense")
                    .disabled(!canSave).opacity(canSave ? 1 : 0.45)
                    .padding(.horizontal, 22).padding(.vertical, 12)
                    .frame(maxWidth: 760).background(Theme.background.opacity(0.94))
            }
            .alert(item: $message) { item in
                Alert(title: Text(item.title), message: Text(item.message), dismissButton: .default(Text("知道了")))
            }
        }.presentationDragIndicator(.visible)
    }

    private var modePicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "这笔怎么承担？")
            HStack(alignment: .top, spacing: 10) {
                modeButton(.shared, title: "多人 AA", subtitle: "选择 2–6 位，精确分摊", symbol: "person.2", identifier: "expense-mode-aa")
                modeButton(.single, title: "一人承担", subtitle: "替一人垫付，也可自己承担", symbol: "person", identifier: "expense-mode-advance")
            }
        }
    }

    private func modeButton(_ mode: ResponsibilityMode, title: String, subtitle: String,
                            symbol: String, identifier: String) -> some View {
        let selected = responsibilityMode == mode
        return Button { selectMode(mode) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Label(title, systemImage: symbol).font(.subheadline.weight(.semibold))
                Text(subtitle).font(.caption).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, minHeight: 66, alignment: .topLeading).padding(15)
                .background(selected ? Theme.accent.opacity(0.09) : Theme.card, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(selected ? Theme.accent.opacity(0.4) : .clear))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityLabel(title)
        .accessibilityValue(selected ? "已选" : "未选")
        .accessibilityHint(subtitle)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func selectMode(_ mode: ResponsibilityMode) {
        focused = nil
        responsibilityMode = mode
        if mode == .single, orderedIDs.count != 1 {
            // Default to another member for the common “I paid for a friend” case.
            // Payer and bearer remain independently selectable, including the same person.
            if let participant = book.members.first(where: { $0.id != payerID }) ?? book.members.first {
                participantIDs = [participant.id]
            }
        } else if mode == .shared, orderedIDs.count < 2 {
            participantIDs = Set(book.members.map(\.id))
        }
    }

    private var amountCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("付款金额").font(.subheadline).foregroundStyle(Theme.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("¥").font(.system(size: 30, weight: .medium, design: .rounded))
                TextField("0.00", text: $amount)
                    .accessibilityIdentifier("expense-amount")
                    .keyboardType(.decimalPad).focused($focused, equals: .amount)
                    .font(.system(size: 46, weight: .semibold, design: .rounded))
                    .monospacedDigit().minimumScaleFactor(0.6)
                    .accessibilityLabel("付款金额，人民币")
                    .onChange(of: amount) { _, value in if value.count > 12 { amount = String(value.prefix(12)) } }
            }
            Text("人民币 · 最多两位小数 · 单笔不超过 999,999.99 元")
                .font(.caption2).foregroundStyle(Theme.secondary)
        }.padding(22).nativeGlass(radius: 26)
    }

    private func memberGrid(payer: Bool) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 85), spacing: 10)], spacing: 10) {
            ForEach(Array(book.members.enumerated()), id: \.element.id) { index, member in
                let selected = payer ? payerID == member.id : participantIDs.contains(member.id)
                Button {
                    focused = nil
                    if payer { payerID = member.id }
                    else if responsibilityMode == .single { participantIDs = [member.id] }
                    else if selected { participantIDs.remove(member.id) }
                    else { participantIDs.insert(member.id) }
                } label: {
                    VStack(spacing: 8) {
                        MemberAvatar(member: member, size: 44)
                            .overlay(alignment: .bottomTrailing) {
                                if selected {
                                    Image(systemName: "checkmark.circle.fill").font(.system(size: 16))
                                        .symbolRenderingMode(.palette).foregroundStyle(Theme.accent, Theme.card)
                                        .offset(x: 3, y: 2)
                                }
                            }
                        Text(member.name).font(.caption.weight(selected ? .semibold : .regular)).lineLimit(1)
                    }.frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(selected ? Theme.accent.opacity(0.09) : Theme.card, in: RoundedRectangle(cornerRadius: 20))
                        .overlay(RoundedRectangle(cornerRadius: 20).stroke(selected ? Theme.accent.opacity(0.4) : .clear))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("expense-\(payer ? "payer" : "participant")-\(index)")
                .accessibilityLabel("\(member.name)，\(payer ? "付款人" : "承担者")")
                .accessibilityValue(selected ? "已选" : "未选")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var sharePreview: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Label(orderedIDs.count == 1 ? "全额承担预览" : "分摊预览", systemImage: "equal.circle").font(.subheadline.weight(.semibold))
                Spacer()
                Text("精确到分").font(.caption).foregroundStyle(Theme.secondary)
            }
            ForEach(Array(book.members.enumerated()).filter { participantIDs.contains($0.element.id) }, id: \.element.id) { index, member in
                HStack {
                    Text(member.name).font(.subheadline)
                    Spacer()
                    Text("¥\(Money.format(shares[member.id] ?? 0))")
                        .font(.system(.subheadline, design: .rounded, weight: .medium)).monospacedDigit()
                        .accessibilityIdentifier("expense-share-\(index)")
                }
            }
            Text(orderedIDs.count == 1 ? "一位承担者承担全部金额，不做均分。" : "不能整除的零头按成员顺序分配；合计始终等于付款金额。")
                .font(.caption2).foregroundStyle(Theme.secondary).lineSpacing(3)
        }.cardSurface()
    }

    private func save() {
        do {
            let expense = Expense(id: existing?.id ?? UUID(), title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                                  amountCents: try Money.parse(amount), payerID: payerID, participantIDs: orderedIDs,
                                  category: category, date: date, note: note.trimmingCharacters(in: .whitespacesAndNewlines))
            if existing == nil { try store.addExpense(expense, to: book.id) }
            else { try store.updateExpense(expense, in: book.id) }
            dismiss()
        } catch { message = MessageAlert(error) }
    }
}

struct ExpenseDetailView: View {
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.dismiss) private var dismiss
    let bookID: UUID
    let expenseID: UUID
    @State private var showEdit = false
    @State private var confirmDelete = false
    @State private var message: MessageAlert?
    private var book: LedgerBook? { store.books.first { $0.id == bookID } }
    private var expense: Expense? { book?.expenses.first { $0.id == expenseID } }

    var body: some View {
        NavigationStack {
            Group {
                if let book, let expense {
                    ScrollView {
                        VStack(spacing: 22) {
                            Image(systemName: expense.category.symbol).font(.system(size: 30))
                                .foregroundStyle(Theme.ink).frame(width: 84, height: 84)
                                .background(expense.category.tintColor, in: RoundedRectangle(cornerRadius: 28))
                            VStack(spacing: 8) {
                                Text(expense.title).font(.title2.bold())
                                Text("¥\(Money.format(expense.amountCents))")
                                    .font(.system(size: 40, weight: .semibold, design: .rounded)).monospacedDigit()
                                Text(expense.date.formatted(date: .abbreviated, time: .omitted))
                                    .font(.subheadline).foregroundStyle(Theme.secondary)
                            }
                            VStack(spacing: 16) {
                                detailRow("付款人", book.member(expense.payerID)?.name ?? "未知成员")
                                detailRow("分类", expense.category.title)
                                detailRow("承担方式", expense.participantIDs.count == 1 ? "一人全额承担" : "\(expense.participantIDs.count) 人 AA")
                                if !expense.note.isEmpty { detailRow("备注", expense.note) }
                            }.cardSurface()
                            let ids = book.members.map(\.id).filter { expense.participantIDs.contains($0) }
                            let shares = (try? SplitCalculator.shares(amountCents: expense.amountCents, participants: ids)) ?? [:]
                            VStack(alignment: .leading, spacing: 16) {
                                SectionTitle(title: ids.count == 1 ? "全额承担者" : "每人应分摊")
                                ForEach(book.members.filter { shares[$0.id] != nil }) { member in
                                    HStack(spacing: 12) {
                                        MemberAvatar(member: member, size: 34)
                                        Text(member.name).font(.subheadline)
                                        Spacer()
                                        Text("¥\(Money.format(shares[member.id] ?? 0))").font(.system(.subheadline, design: .rounded, weight: .semibold))
                                    }
                                }
                            }.cardSurface()
                            if ids.count == 1, let participantID = ids.first {
                                let payer = book.member(expense.payerID)?.name ?? "未知成员"
                                let participant = book.member(participantID)?.name ?? "未知成员"
                                Text(participantID == expense.payerID
                                     ? "\(payer)自己付款、自己承担全额，本笔不产生应收应付。"
                                     : "本笔由\(payer)先付、\(participant)承担全额，记为\(participant) → \(payer) ¥\(Money.format(expense.amountCents))。最终应转金额以结算页合并结果为准。")
                                    .font(.caption).foregroundStyle(Theme.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .accessibilityIdentifier("expense-detail-responsibility")
                            }
                            Button(role: .destructive) { confirmDelete = true } label: {
                                Label("删除这笔账单", systemImage: "trash").font(.subheadline).padding(12)
                            }.disabled(store.recoveryRequired)
                        }.padding(22).frame(maxWidth: 700).frame(maxWidth: .infinity)
                    }
                    .sheet(isPresented: $showEdit) { ExpenseEditorView(book: book, existing: expense) }
                } else {
                    EmptyPanel(symbol: "receipt", title: "这笔记录已删除", message: "回到账本继续查看其他记录。")
                }
            }
            .pageBackground()
            .navigationTitle("账单详情").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button("编辑") { showEdit = true }.disabled(expense == nil || store.recoveryRequired) }
            }
            .confirmationDialog("删除后无法撤销。已有的结清记录不会删除，请核对结算余额。", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("删除账单", role: .destructive) {
                    do { try store.deleteExpense(id: expenseID, from: bookID); dismiss() }
                    catch { message = MessageAlert(error) }
                }
                Button("取消", role: .cancel) {}
            }
            .alert(item: $message) { Alert(title: Text($0.title), message: Text($0.message), dismissButton: .default(Text("知道了"))) }
        }.presentationDragIndicator(.visible)
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title).foregroundStyle(Theme.secondary)
            Spacer(minLength: 24)
            Text(value).multilineTextAlignment(.trailing)
        }.font(.subheadline)
    }
}
