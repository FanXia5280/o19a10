import SwiftUI

struct LedgerHomeView: View {
    @EnvironmentObject private var store: LedgerStore
    @State private var showBooks = false
    @State private var showCreate = false
    @State private var showExpense = false
    @State private var selectedExpense: Expense?
    @State private var sharedBook: LedgerBook?
    @State private var search = ""
    @State private var category: ExpenseCategory?
    @State private var message: MessageAlert?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if let book = store.selectedBook {
                    header(book)
                    summary(book)
                    expenses(book)
                } else {
                    welcome
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 12)
            .padding(.bottom, 28)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .pageBackground()
        .navigationTitle("合账")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let book = store.selectedBook {
                    Button { sharedBook = book } label: {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 18))
                    }
                    .accessibilityLabel("分享账本图片")
                    .accessibilityIdentifier("share-ledger-book")
                }
                Button { showBooks = true } label: {
                    Image(systemName: "square.stack").font(.system(size: 18))
                }
                .accessibilityLabel("切换和管理账本")
            }
        }
        .searchable(text: $search, prompt: "搜索账单或备注")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if store.selectedBook != nil {
                PrimaryButton(title: "记一笔", symbol: "plus") { showExpense = true }
                    .accessibilityIdentifier("new-expense")
                    .disabled(store.recoveryRequired)
                    .padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 12)
                    .frame(maxWidth: 760)
                    .background(Theme.background.opacity(0.9))
            }
        }
        .sheet(isPresented: $showBooks) { BookPickerView() }
        .sheet(isPresented: $showCreate) { BookEditorView() }
        .sheet(isPresented: $showExpense) {
            if let book = store.selectedBook { ExpenseEditorView(book: book) }
        }
        .sheet(item: $selectedExpense) { expense in
            if let book = store.selectedBook { ExpenseDetailView(bookID: book.id, expenseID: expense.id) }
        }
        .sheet(item: $sharedBook) { book in LedgerShareView(book: book) }
        .alert(item: $message) { item in
            Alert(title: Text(item.title), message: Text(item.message), dismissButton: .default(Text("知道了")))
        }
    }

    private func header(_ book: LedgerBook) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(Date.now.formatted(.dateTime.month(.wide).day().weekday(.wide)))
                    .font(.caption).foregroundStyle(Theme.secondary)
                Text("一起花，轻松分。")
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .tracking(-0.8)
            }
            Spacer(minLength: 0)
            Text(book.emoji).font(.system(size: 28))
                .frame(width: 60, height: 60).nativeGlass(radius: 22)
                .accessibilityHidden(true)
        }
    }

    private func summary(_ book: LedgerBook) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                Button { showBooks = true } label: {
                    HStack(spacing: 7) {
                        Text(book.name).font(.system(.subheadline, design: .rounded, weight: .semibold))
                        Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                    }
                }.buttonStyle(.plain)
                Spacer()
                Text("CNY").font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(2).padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Theme.ink.opacity(0.07), in: Capsule())
            }
            VStack(alignment: .leading, spacing: 7) {
                Text("这本账，一共花了").font(.subheadline).opacity(0.72)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("¥").font(.system(size: 25, weight: .medium, design: .rounded))
                    Text(Money.format(book.totalCents))
                        .font(.system(size: 46, weight: .semibold, design: .rounded))
                        .monospacedDigit().tracking(-2)
                        .minimumScaleFactor(0.45).lineLimit(1)
                        .contentTransition(.numericText())
                }
            }
            Rectangle().fill(Theme.ink.opacity(0.12)).frame(height: 1)
            HStack(alignment: .center) {
                HStack(spacing: -9) {
                    ForEach(book.members) { MemberAvatar(member: $0, size: 31) }
                }.accessibilityLabel("共 \(book.members.count) 位成员")
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 3) {
                    Text("\(book.members.count) 人同行 · \(book.expenses.count) 笔记录")
                        .font(.caption.weight(.semibold))
                    Text(book.outstandingCents == 0 ? "账目已平，快乐继续" : "待结算 ¥\(Money.format(book.outstandingCents))")
                        .font(.caption2).opacity(0.72)
                }
            }
        }
        .padding(24).foregroundStyle(Theme.ink)
        .background {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Theme.lime.gradient)
                Circle().strokeBorder(Theme.ink.opacity(0.035), lineWidth: 26)
                    .frame(width: 210, height: 210).offset(x: 88, y: -80)
            }.clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        }
    }

    @ViewBuilder
    private func expenses(_ book: LedgerBook) -> some View {
        let filtered = book.sortedExpenses.filter { expense in
            (category == nil || expense.category == category) &&
            (search.isEmpty || expense.title.localizedCaseInsensitiveContains(search) || expense.note.localizedCaseInsensitiveContains(search))
        }
        VStack(alignment: .leading, spacing: 18) {
            SectionTitle(title: "每一笔，都算数", subtitle: "\(filtered.count) 笔")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 9) {
                    categoryChip("全部", value: nil)
                    ForEach(ExpenseCategory.allCases, id: \.self) { categoryChip($0.title, value: $0) }
                }.padding(.vertical, 2)
            }
            if filtered.isEmpty {
                EmptyPanel(symbol: search.isEmpty && category == nil ? "receipt" : "magnifyingglass",
                           title: search.isEmpty && category == nil ? "还没有第一笔" : "没有找到这笔账",
                           message: search.isEmpty && category == nil ? "从一顿饭、一杯咖啡开始。\n谁先垫付，合账帮你记清。" : "试试其他关键词，或切换分类。")
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 26))
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(Array(filtered.enumerated()), id: \.element.id) { index, expense in
                        if index == 0 || !Calendar.current.isDate(expense.date, inSameDayAs: filtered[index - 1].date) {
                            Text(dayLabel(expense.date))
                                .font(.caption.weight(.medium)).foregroundStyle(Theme.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, index == 0 ? 0 : 20).padding(.bottom, 11)
                        }
                        Button { selectedExpense = expense } label: { ExpenseRow(expense: expense, book: book) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button { selectedExpense = expense } label: { Label("查看与编辑", systemImage: "pencil") }
                            }
                        if index < filtered.count - 1 && Calendar.current.isDate(expense.date, inSameDayAs: filtered[index + 1].date) {
                            Divider().padding(.leading, 68).padding(.vertical, 5)
                        }
                    }
                }
            }
        }
    }

    private func categoryChip(_ title: String, value: ExpenseCategory?) -> some View {
        Button { withAnimation(.snappy) { category = value } } label: {
            Text(title).font(.caption.weight(.semibold)).padding(.horizontal, 16).padding(.vertical, 10)
                .foregroundStyle(category == value ? Theme.card : Theme.secondary)
                .background(category == value ? Theme.accent : Theme.card, in: Capsule())
        }.buttonStyle(.plain).accessibilityAddTraits(category == value ? .isSelected : [])
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 28) {
            HStack {
                Text("好朋友，\n好好算账。")
                    .font(.system(size: 39, weight: .bold, design: .rounded)).tracking(-1.4)
                Spacer()
            }
            Text("聚餐、旅行、日常小聚。\n账本 2–6 人，多人 AA 或替一人垫付。")
                .font(.subheadline).foregroundStyle(Theme.secondary).lineSpacing(6)
            ZStack {
                RoundedRectangle(cornerRadius: 36).fill(Theme.lime.gradient)
                HStack(spacing: -12) {
                    ForEach(0..<3) { index in
                        Image(systemName: index == 0 ? "cup.and.saucer.fill" : index == 1 ? "arrow.left.arrow.right" : "checkmark")
                            .font(.system(size: 28, weight: .medium)).foregroundStyle(Theme.ink)
                            .frame(width: 86, height: 98)
                            .nativeGlass(radius: 30)
                            .rotationEffect(.degrees(index == 0 ? -12 : index == 2 ? 12 : 0))
                            .offset(y: index == 1 ? -10 : 10)
                    }
                }.padding(.horizontal)
            }.frame(height: 225).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                Label("每笔精确到分，零头也不丢", systemImage: "equal.circle")
                Label("本机保存，不登录、不上传账单", systemImage: "lock.shield")
                Label("谁该转给谁，一眼就明白", systemImage: "arrow.triangle.swap")
            }.font(.subheadline).foregroundStyle(Theme.secondary)
            PrimaryButton(title: "创建第一个账本", symbol: "plus") { showCreate = true }
                .accessibilityIdentifier("create-first-book")
                .disabled(store.recoveryRequired)
            Button("先看看演示账本") {
                do { _ = try store.createDemoBook() } catch { message = MessageAlert(error) }
            }.font(.subheadline).frame(maxWidth: .infinity).disabled(store.recoveryRequired)
            Text("演示数据会单独标记，不会混入你的真实账单。")
                .font(.caption2).foregroundStyle(Theme.secondary).frame(maxWidth: .infinity)
        }.padding(.top, 16)
    }

    private func dayLabel(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "今天" }
        if Calendar.current.isDateInYesterday(date) { return "昨天" }
        return date.formatted(.dateTime.year().month().day())
    }
}

struct ExpenseRow: View {
    let expense: Expense
    let book: LedgerBook

    private var responsibility: String {
        let payer = book.member(expense.payerID)?.name ?? "未知成员"
        if expense.participantIDs.count == 1, let participantID = expense.participantIDs.first {
            let participant = book.member(participantID)?.name ?? "未知成员"
            return participantID == expense.payerID ? "\(payer)自己承担全额" : "\(payer)垫付 · \(participant)承担全额"
        }
        return "\(payer)垫付 · \(expense.participantIDs.count) 人 AA"
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: expense.category.symbol)
                .font(.system(size: 19, weight: .medium)).foregroundStyle(Theme.ink)
                .frame(width: 52, height: 52)
                .background(expense.category.tintColor, in: RoundedRectangle(cornerRadius: 18))
            VStack(alignment: .leading, spacing: 5) {
                Text(expense.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(responsibility)
                    .font(.caption).foregroundStyle(Theme.secondary).lineLimit(2)
                    .accessibilityIdentifier("expense-row-responsibility-\(expense.id.uuidString)")
            }
            Spacer(minLength: 6)
            Text("¥\(Money.format(expense.amountCents))")
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }.padding(.vertical, 9).contentShape(Rectangle())
    }
}
