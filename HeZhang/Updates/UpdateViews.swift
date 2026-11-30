import SwiftUI
import UIKit

struct UpdateSettingsView: View {
    @ObservedObject private var manager: UpdateManager

    init(manager: UpdateManager) {
        self.manager = manager
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("应用更新")
                        .font(.title2.weight(.semibold))
                    Text("当前版本 \(manager.currentVersion)（\(manager.currentBuild)）")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                sourceSection
                statusSection

                if let update = manager.availableUpdate {
                    updateAvailableSection(update)
                }

                Text("账本数据仅保存在本机，检查更新不会上传账单内容。下载 IPA 后可在系统分享面板选择 LCsign；是否能接收及签名取决于该工具的支持。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
            .frame(maxWidth: 620, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("应用更新")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var sourceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("更新源", systemImage: "link")
                .font(.headline)
            TextField("HTTPS manifest 地址", text: Binding(
                get: { manager.manifestURLString },
                set: { manager.manifestURLString = $0 }
            ))
            .font(.callout.monospaced())
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.URL)
            .textContentType(.URL)
            .padding(12)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
            .disabled(manager.isChecking || manager.isDownloading)
            .accessibilityLabel("HTTPS 更新 manifest 地址")

            HStack(spacing: 12) {
                Button("恢复默认源") {
                    manager.resetManifestURLToDefault()
                }
                .font(.subheadline.weight(.medium))
                .disabled(manager.isChecking || manager.isDownloading)

                Spacer(minLength: 8)

                Button {
                    Task { await manager.checkForUpdates(silent: false) }
                } label: {
                    HStack(spacing: 8) {
                        if manager.isChecking {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                        Text(manager.isChecking ? "检查中" : "检查更新")
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .foregroundStyle(UpdatePalette.ink)
                    .background(UpdatePalette.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(manager.isChecking || manager.isDownloading)
                .accessibilityHint("连接更新源检查新版本")
            }
        }
        .padding(16)
        .updateGlass(cornerRadius: 18)
    }

    private var statusSection: some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: manager.errorMessage == nil ? "info.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(manager.errorMessage == nil ? UpdatePalette.accent : Color.red)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(manager.statusMessage)
                    .font(.subheadline.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                if let error = manager.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .updateGlass(cornerRadius: 16)
    }

    private func updateAvailableSection(_ update: UpdateManifest) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundStyle(UpdatePalette.accent)
                Text("发现新版本")
                    .font(.headline)
                Spacer(minLength: 4)
                Text("\(update.version) (\(update.build))")
                    .font(.subheadline.monospacedDigit().weight(.semibold))
            }
            Text(update.releaseNotes)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(5)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                manager.shouldPresentUpdate = true
            } label: {
                Label("查看更新", systemImage: "arrow.down.circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .foregroundStyle(UpdatePalette.ink)
                    .background(UpdatePalette.accent, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .updateGlass(cornerRadius: 18)
    }
}

struct UpdatePromptView: View {
    @ObservedObject private var manager: UpdateManager
    @Environment(\.dismiss) private var dismiss
    @State private var isSharing = false
    @State private var downloadTask: Task<Void, Never>?

    init(manager: UpdateManager) {
        self.manager = manager
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            header

            if let update = manager.availableUpdate {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(update.releaseNotes)
                            .font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                        if let date = update.publishedAt, !date.isEmpty {
                            Text("发布于 \(date)")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Text("最低系统版本：iOS \(update.minimumOSVersion)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .updateGlass(cornerRadius: 16)
                }
                .frame(maxHeight: .infinity)

                if manager.isDownloading {
                    downloadProgress
                }

                if let error = manager.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("下载完成后会打开系统分享面板，请自行选择 LCsign。签名和安装由该工具完成。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                actions
            } else {
                Text("更新信息已不再可用，请重新检查更新。")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                Button("关闭") { close() }
                    .buttonStyle(.borderedProminent)
                    .tint(UpdatePalette.accent)
                    .foregroundStyle(UpdatePalette.ink)
            }
        }
        .padding(22)
        .frame(maxWidth: 560, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .onDisappear {
            downloadTask?.cancel()
        }
        .sheet(isPresented: $isSharing) {
            if let fileURL = manager.downloadedIPAURL {
                IPAActivitySheet(activityItems: [fileURL])
                    .presentationBackground(.regularMaterial)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "arrow.down.app.fill")
                .font(.title2)
                .foregroundStyle(UpdatePalette.accent)
                .frame(width: 46, height: 46)
                .updateGlass(cornerRadius: 14)
            VStack(alignment: .leading, spacing: 5) {
                Text("合账有新版本")
                    .font(.title3.weight(.semibold))
                if let update = manager.availableUpdate {
                    Text("版本 \(update.version)（\(update.build)） · 当前 \(manager.currentVersion)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var downloadProgress: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(manager.statusMessage)
                    .font(.subheadline)
                    .lineLimit(2)
                Spacer(minLength: 8)
                Button("取消") { manager.cancelDownload() }
                    .font(.subheadline.weight(.medium))
            }
            if let progress = manager.downloadProgress {
                ProgressView(value: progress)
                Text("\(Int(progress * 100))%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            } else {
                ProgressView()
                    .progressViewStyle(.linear)
            }
        }
        .padding(14)
        .updateGlass(cornerRadius: 14)
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button("稍后") { close() }
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 13))
                .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Color.primary.opacity(0.08)))
                .disabled(manager.isDownloading)

            if manager.downloadedIPAURL != nil {
                Button {
                    isSharing = true
                } label: {
                    Label("分享到…", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .foregroundStyle(UpdatePalette.ink)
                        .background(UpdatePalette.accent, in: RoundedRectangle(cornerRadius: 13))
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    downloadTask = Task {
                        do {
                            _ = try await manager.downloadUpdate()
                            guard !Task.isCancelled, manager.downloadedIPAURL != nil else { return }
                            isSharing = true
                        } catch {
                            // The manager publishes the localized failure for this view.
                        }
                    }
                } label: {
                    Label("下载 IPA", systemImage: "arrow.down.to.line")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .foregroundStyle(UpdatePalette.ink)
                        .background(UpdatePalette.accent, in: RoundedRectangle(cornerRadius: 13))
                }
                .buttonStyle(.plain)
                .disabled(manager.isDownloading)
            }
        }
    }

    private func close() {
        manager.dismissUpdate()
        dismiss()
    }
}

private struct IPAActivitySheet: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
        if let popover = controller.popoverPresentationController {
            popover.sourceView = controller.view
            popover.sourceRect = CGRect(
                x: controller.view.bounds.midX,
                y: controller.view.bounds.midY,
                width: 0,
                height: 0
            )
            popover.permittedArrowDirections = []
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

private enum UpdatePalette {
    static let accent = Color(red: 0.71, green: 0.95, blue: 0.41)
    static let ink = Color(red: 0.10, green: 0.20, blue: 0.06)
}

private extension View {
    @ViewBuilder
    func updateGlass(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
        }
        #else
        self.background(.ultraThinMaterial, in: shape)
        #endif
    }
}
