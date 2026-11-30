import SwiftUI

struct BookPickerView: View {
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.dismiss) private var dismiss
    @State private var showCreate = false
    @State private var editBook: LedgerBook?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("每次相聚，都有一本。")
                        .font(.system(.title2, design: .rounded, weight: .bold)).padding(.vertical, 8)
                    if store.books.isEmpty {
                        EmptyPanel(symbol: "books.vertical", title: "从一个新账本开始", message: "把同行的人加进来，就可以记第一笔。")
                    }
                    ForEach(store.books) { book in
                        HStack(spacing: 12) {
                            Button {
                                store.selectedBookID = book.id
                                dismiss()
                            } label: {
                                HStack(spacing: 14) {
                                    Text(book.emoji).font(.system(size: 27))
                                        .frame(width: 54, height: 54).background(Theme.background, in: RoundedRectangle(cornerRadius: 18))
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack(spacing: 6) {
                                            Text(book.name).font(.headline).lineLimit(1)
                                            if book.isDemo { Text("演示").font(.caption2).padding(4).background(Theme.lime, in: Capsule()).foregroundStyle(Theme.ink) }
                                        }
                                        Text("\(book.members.count) 人 · \(book.expenses.count) 笔 · ¥\(Money.format(book.totalCents))")
                                            .font(.caption).foregroundStyle(Theme.secondary).lineLimit(1)
                                    }
                                    Spacer(minLength: 0)
                                    if store.selectedBookID == book.id {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                                    }
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            Button { editBook = book } label: { Image(systemName: "ellipsis").padding(10) }
                                .accessibilityLabel("管理\(book.name)")
                        }.cardSurface(radius: 24)
                    }
                    PrimaryButton(title: "新建账本", symbol: "plus") { showCreate = true }
                        .disabled(store.recoveryRequired)
                }.padding(22).frame(maxWidth: 760).frame(maxWidth: .infinity)
            }
            .pageBackground().navigationTitle("我的账本").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .sheet(isPresented: $showCreate) { BookEditorView() }
            .sheet(item: $editBook) { BookEditorView(book: $0) }
        }.presentationDragIndicator(.visible)
    }
}

struct BookEditorView: View {
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.dismiss) private var dismiss
    let book: LedgerBook?
    @State private var name: String
    @State private var emoji: String
    @State private var count = 3
    @State private var names = ["我", "", "", "", "", ""]
    @State private var message: MessageAlert?
    @State private var confirmDelete = false
    private let emojis = ["🌿", "🍜", "🏕️", "☕️", "🏖️", "🎉"]

    init(book: LedgerBook? = nil) {
        self.book = book
        _name = State(initialValue: book?.name ?? "")
        _emoji = State(initialValue: book?.emoji ?? "🌿")
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (book != nil || names.prefix(count).allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) &&
        !store.recoveryRequired
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 8) {
                        ForEach(emojis, id: \.self) { item in
                            Button { emoji = item } label: {
                                Text(item).font(.system(size: 27)).frame(maxWidth: .infinity).padding(.vertical, 12)
                                    .background(emoji == item ? Theme.accent.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 16))
                            }.buttonStyle(.plain).accessibilityLabel("账本封面 \(item)")
                                .accessibilityAddTraits(emoji == item ? .isSelected : [])
                        }
                    }.listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                    TextField("账本名，例如：周末去山里", text: $name)
                        .accessibilityIdentifier("book-name")
                        .onChange(of: name) { _, value in if value.count > 30 { name = String(value.prefix(30)) } }
                } header: { Text("给这次相聚起个名字") }

                if let book {
                    Section {
                        NavigationLink {
                            MembersView(bookID: book.id)
                        } label: { Label("管理同行成员", systemImage: "person.2") }
                        LabeledContent("创建于", value: book.createdAt.formatted(date: .abbreviated, time: .omitted))
                        LabeledContent("记账币种", value: "人民币 CNY")
                    } footer: { Text("修改成员姓名不会改变历史金额；已有记账或结清记录的成员不能删除。") }
                    Section {
                        Button("删除整个账本", role: .destructive) { confirmDelete = true }
                            .disabled(store.recoveryRequired)
                    } footer: { Text("删除会移除本账本全部消费和结清记录，建议先在设置中导出备份。") }
                } else {
                    Section {
                        Stepper(value: $count, in: LedgerLimits.minimumMembers...LedgerLimits.maximumMembers) {
                            HStack { Text("同行人数"); Spacer(); Text("\(count) 人").foregroundStyle(Theme.accent).monospacedDigit() }
                        }
                        ForEach(0..<count, id: \.self) { index in
                            HStack(spacing: 12) {
                                Text("\(index + 1)").font(.caption.bold()).foregroundStyle(Theme.ink)
                                    .frame(width: 28, height: 28).background(Theme.palette[index], in: Circle())
                                TextField(index == 0 ? "你的称呼" : "成员 \(index + 1) 的称呼", text: $names[index])
                                    .accessibilityIdentifier("member-name-\(index)")
                                    .onChange(of: names[index]) { _, value in if value.count > 16 { names[index] = String(value.prefix(16)) } }
                            }
                        }
                    } header: { Text("账本里的成员") } footer: { Text("账本需有 2–6 位成员。每笔可选 1–6 位承担者：多人 AA，或由一人承担全额；付款人可以不参与承担。姓名需不同，方便核对。") }
                }
            }
            .scrollContentBackground(.hidden).pageBackground()
            .navigationTitle(book == nil ? "新建账本" : "管理账本").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("保存") { save() }.fontWeight(.semibold).disabled(!canSave).accessibilityIdentifier("save-book") }
            }
            .confirmationDialog("删除“\(book?.name ?? "")”及其所有记录？此操作无法撤销。", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("永久删除账本", role: .destructive) {
                    guard let book else { return }
                    do { try store.deleteBook(id: book.id); dismiss() } catch { message = MessageAlert(error) }
                }
                Button("取消", role: .cancel) {}
            }
            .alert(item: $message) { Alert(title: Text($0.title), message: Text($0.message), dismissButton: .default(Text("知道了"))) }
        }.presentationDragIndicator(.visible)
    }

    private func save() {
        do {
            if let book { try store.updateBook(id: book.id, name: name, emoji: emoji) }
            else { _ = try store.createBook(name: name, emoji: emoji, memberNames: Array(names.prefix(count))) }
            dismiss()
        } catch { message = MessageAlert(error) }
    }
}

private struct MembersView: View {
    @EnvironmentObject private var store: LedgerStore
    let bookID: UUID
    @State private var memberToEdit: Member?
    @State private var memberToDelete: Member?
    @State private var draft = ""
    @State private var showAdd = false
    @State private var showRename = false
    @State private var message: MessageAlert?
    private var book: LedgerBook? { store.books.first { $0.id == bookID } }

    var body: some View {
        List {
            if let book {
                Section {
                    ForEach(book.members) { member in
                        HStack(spacing: 12) {
                            MemberAvatar(member: member, size: 38)
                            Text(member.name)
                            Spacer()
                            Button("改名") { memberToEdit = member; draft = member.name; showRename = true }
                                .font(.caption).buttonStyle(.borderless)
                        }.swipeActions {
                            Button(role: .destructive) { memberToDelete = member } label: { Label("移除", systemImage: "trash") }
                        }
                    }
                } footer: { Text("账本始终保留 2–6 位成员。有历史记录的成员不能移除。增加成员不会改变旧账的承担者和分摊结果。") }
                Section {
                    Button { draft = ""; showAdd = true } label: { Label("添加同行成员", systemImage: "person.badge.plus") }
                        .disabled(book.members.count >= LedgerLimits.maximumMembers || store.recoveryRequired)
                }
            }
        }
        .scrollContentBackground(.hidden).pageBackground().navigationTitle("同行成员")
        .alert("修改称呼", isPresented: $showRename) {
            TextField("称呼", text: $draft)
            Button("保存") {
                guard let member = memberToEdit else { return }
                perform { try store.updateMember(id: member.id, in: bookID, name: draft) }
            }
            Button("取消", role: .cancel) {}
        }
        .alert("添加成员", isPresented: $showAdd) {
            TextField("称呼", text: $draft)
            Button("添加") { perform { try store.addMember(name: draft, to: bookID) } }
            Button("取消", role: .cancel) {}
        } message: { Text("一个账本最多 6 人。") }
        .confirmationDialog("移除这位成员？", isPresented: Binding(get: { memberToDelete != nil }, set: { if !$0 { memberToDelete = nil } }), titleVisibility: .visible) {
            Button("移除成员", role: .destructive) {
                if let member = memberToDelete { perform { try store.deleteMember(id: member.id, from: bookID) } }
                memberToDelete = nil
            }
            Button("取消", role: .cancel) { memberToDelete = nil }
        }
        .alert(item: $message) { Alert(title: Text($0.title), message: Text($0.message), dismissButton: .default(Text("知道了"))) }
    }

    private func perform(_ operation: () throws -> Void) {
        do { try operation() } catch { message = MessageAlert(error) }
    }
}
