import SwiftUI

@main
@MainActor
struct HeZhangApp: App {
    @StateObject private var store: LedgerStore
    @StateObject private var updates = UpdateManager()
    @AppStorage("appearance") private var appearance = "system"

    init() {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        let directory = arguments.contains("--ui-testing")
            ? FileManager.default.temporaryDirectory.appendingPathComponent("HeZhangUITest-\(UUID().uuidString)") : nil
        if arguments.contains("--ui-testing") { UserDefaults.standard.set("light", forKey: "appearance") }
        let instance = LedgerStore(directory: directory)
        if arguments.contains("--demo-preview") { _ = try? instance.createDemoBook() }
        _store = StateObject(wrappedValue: instance)
        #else
        _store = StateObject(wrappedValue: LedgerStore())
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(updates)
                .tint(Theme.accent)
                .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
        }
    }
}

private struct RootView: View {
    @EnvironmentObject private var store: LedgerStore
    @EnvironmentObject private var updates: UpdateManager

    var body: some View {
        TabView {
            NavigationStack { LedgerHomeView() }
                .tabItem { Label("账本", systemImage: "square.stack.3d.up") }
            NavigationStack { SettlementView() }
                .tabItem { Label("结算", systemImage: "arrow.left.arrow.right") }
            NavigationStack { SettingsView() }
                .tabItem { Label("设置", systemImage: "slider.horizontal.3") }
        }
        .task {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--ui-testing") { return }
            #endif
            await updates.checkForUpdates(silent: true)
        }
        .sheet(isPresented: $updates.shouldPresentUpdate) {
            UpdatePromptView(manager: updates)
        }
        .overlay(alignment: .top) {
            if let message = store.persistenceError {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "externaldrive.badge.exclamationmark")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.recoveryRequired ? "账本需要恢复" : "账本未能保存").font(.headline)
                        Text(message).font(.caption)
                        if store.recoveryRequired {
                            Text("为保护原文件，已暂停写入。请在设置中导出原始文件，再恢复。")
                                .font(.caption)
                        }
                    }
                    Spacer(minLength: 0)
                    if !store.recoveryRequired {
                        Button { store.persistenceError = nil } label: { Image(systemName: "xmark") }
                    }
                }
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(.orange.opacity(0.5)))
                .padding()
                .accessibilityElement(children: .combine)
            }
        }
    }
}
