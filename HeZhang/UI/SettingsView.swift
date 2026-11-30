import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var store: LedgerStore
    @EnvironmentObject private var updates: UpdateManager
    @AppStorage("appearance") private var appearance = "system"
    @State private var sharedFile: LedgerSharedFile?
    @State private var message: MessageAlert?
    @State private var showImport = false
    @State private var pendingImport: URL?
    @State private var confirmImport = false
    @State private var confirmReset = false
    @State private var hasExported = false

    var body: some View {
        Form {
            Section {
                HStack(spacing: 17) {
                    Image("BrandMark").resizable().frame(width: 66, height: 66)
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                    VStack(alignment: .leading, spacing: 5) {
                        Text("合账").font(.system(.title2, design: .rounded, weight: .bold))
                        Text("把账算清，把快乐留下。")
                            .font(.caption).foregroundStyle(Theme.secondary)
                        Text("v\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0") · 本地账本")
                            .font(.caption2).foregroundStyle(Theme.secondary)
                    }
                }.padding(.vertical, 8)
            }.listRowBackground(Color.clear)

            Section("使用偏好") {
                Picker(selection: $appearance) {
                    Text("跟随系统").tag("system")
                    Text("浅色").tag("light")
                    Text("深色").tag("dark")
                } label: { Label("外观", systemImage: "circle.lefthalf.filled") }
                .pickerStyle(.menu)
                .accessibilityIdentifier("appearance-picker")
                NavigationLink { BookPickerContentView() } label: { Label("账本管理", systemImage: "books.vertical") }
            }
            Section {
                NavigationLink { UpdateSettingsView(manager: updates) } label: {
                    Label("应用更新", systemImage: "arrow.down.app")
                }
            } header: { Text("保持新鲜") } footer: { Text("打开软件会自动检查已配置的更新源。下载完成后，通过系统分享选择 LCsign 签名；不能在应用内直接安装。") }

            Section {
                Button { exportBackup() } label: { Label("导出完整备份", systemImage: "externaldrive.badge.plus") }
                Button { showImport = true } label: { Label("从备份恢复", systemImage: "arrow.counterclockwise") }
                    .disabled(store.recoveryRequired)
                if let book = store.selectedBook {
                    Button {
                        do { sharedFile = LedgerSharedFile(url: try LedgerExport.csv(book: book)) }
                        catch { message = MessageAlert(error) }
                    } label: { Label("导出当前账本 CSV", systemImage: "tablecells") }
                }
                if store.recoveryRequired {
                    Button("备份后重置为新账本", role: .destructive) { confirmReset = true }
                        .disabled(!hasExported)
                }
            } header: { Text("数据掌握在自己手里") } footer: { Text("全部账目保存在这台设备，不做云端同步。卸载 App 会删除本机数据，请定期备份。恢复备份会替换全部账本，旧数据会额外保留一份本机备份。CSV 仅用于查看，不能恢复。") }

            Section {
                Label("无账号、无广告、无统计 SDK", systemImage: "hand.raised")
                Label("金额以整数分计算，不丢零头", systemImage: "equal.circle")
                Label("账本 2–6 人，每笔由 1–6 人承担", systemImage: "person.2")
                Label("多人 AA，或替一人全额垫付", systemImage: "person.crop.circle.badge.checkmark")
            } header: { Text("简单，也认真") } footer: {
                Text("只有检查更新、下载 IPA 时会访问你设置的更新服务器；账本不会随请求上传。分享或导出包含成员姓名和消费详情，请自行保管。合账只做记录，不代收款、不发起转账。")
            }
        }
        .scrollContentBackground(.hidden).pageBackground()
        .navigationTitle("设置").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $sharedFile) { LedgerShareSheet(url: $0.url) }
        .fileImporter(isPresented: $showImport, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { pendingImport = url; confirmImport = true }
            case .failure(let error): message = MessageAlert(error, title: "无法打开备份")
            }
        }
        .confirmationDialog("用备份替换这台设备上的全部账本？不会与现有数据合并。", isPresented: $confirmImport, titleVisibility: .visible) {
            Button("确认恢复备份", role: .destructive) { restoreBackup() }
            Button("取消", role: .cancel) { pendingImport = nil }
        }
        .confirmationDialog("已先导出原始文件。是否将当前账本重置为空？原文件还会另存为一份独立备份。", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("确认重置", role: .destructive) {
                do { try store.resetAfterExport(); hasExported = false }
                catch { message = MessageAlert(error) }
            }
            Button("取消", role: .cancel) {}
        }
        .alert(item: $message) { Alert(title: Text($0.title), message: Text($0.message), dismissButton: .default(Text("知道了"))) }
    }

    private func exportBackup() {
        do {
            sharedFile = LedgerSharedFile(url: try store.exportBackup())
            hasExported = true
        } catch { message = MessageAlert(error) }
    }

    private func restoreBackup() {
        guard let url = pendingImport else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped { url.stopAccessingSecurityScopedResource() }
            pendingImport = nil
        }
        do {
            try store.importBackup(from: url)
            message = MessageAlert(title: "已恢复", message: "备份中的账本已恢复到这台设备。")
        } catch { message = MessageAlert(error, title: "恢复失败，原账本未改动") }
    }
}

private struct BookPickerContentView: View {
    @EnvironmentObject private var store: LedgerStore
    @State private var showNew = false
    @State private var editing: LedgerBook?
    var body: some View {
        List {
            ForEach(store.books) { book in
                Button { editing = book } label: {
                    HStack(spacing: 12) {
                        Text(book.emoji).font(.title2)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(book.name).foregroundStyle(.primary)
                            Text("\(book.members.count) 人 · \(book.expenses.count) 笔").font(.caption).foregroundStyle(Theme.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.secondary)
                    }.padding(.vertical, 5)
                }
            }
            Button { showNew = true } label: { Label("新建账本", systemImage: "plus") }.disabled(store.recoveryRequired)
        }
        .scrollContentBackground(.hidden).pageBackground().navigationTitle("账本管理")
        .sheet(isPresented: $showNew) { BookEditorView() }
        .sheet(item: $editing) { BookEditorView(book: $0) }
    }
}

struct LedgerSharedFile: Identifiable {
    let id = UUID()
    let url: URL
}

struct LedgerShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let popover = controller.popoverPresentationController {
            popover.sourceView = controller.view
            popover.sourceRect = CGRect(x: 1, y: 1, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        return controller
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

enum LedgerExport {
    static func csv(book: LedgerBook) throws -> URL {
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.calendar = Calendar(identifier: .gregorian)
        dateFormatter.timeZone = .current
        dateFormatter.dateFormat = "yyyy-MM-dd"
        var rows: [[String]] = [["类型", "日期", "标题", "垫付/付款人", "承担成员/收款人", "人民币金额", "分类", "备注"]]
        for expense in book.sortedExpenses {
            rows.append(["消费", dateFormatter.string(from: expense.date), expense.title,
                         book.member(expense.payerID)?.name ?? "",
                         book.members.filter { expense.participantIDs.contains($0.id) }.map(\.name).joined(separator: "、"),
                         Money.format(expense.amountCents), expense.category.title, expense.note])
        }
        for record in book.settlements.sorted(by: { $0.date > $1.date }) {
            rows.append(["已转账", dateFormatter.string(from: record.date), "结清记录",
                         book.member(record.fromMemberID)?.name ?? "", book.member(record.toMemberID)?.name ?? "",
                         Money.format(record.amountCents), "", "仅记录，不发起支付"])
        }
        let content = "\u{FEFF}" + rows.map { $0.map(escape).joined(separator: ",") }.joined(separator: "\r\n")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("HeZhangExports", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("合账-账单-\(UUID().uuidString.prefix(8)).csv")
        try content.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url.path)
        return url
    }

    private static func escape(_ text: String) -> String {
        // 防止表格软件将不可信成员名、标题或备注当作公式执行。
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let safe = trimmed.first.map { "=+-@\t\r".contains($0) } == true ? "'" + text : text
        return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
