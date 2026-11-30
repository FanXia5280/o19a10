import Foundation
import Combine
import CryptoKit

@MainActor
final class UpdateManager: ObservableObject {
    @Published var shouldPresentUpdate = false
    @Published private(set) var availableUpdate: UpdateManifest?
    @Published private(set) var isChecking = false
    @Published private(set) var isDownloading = false
    @Published private(set) var downloadProgress: Double?
    @Published private(set) var downloadedIPAURL: URL?
    @Published private(set) var statusMessage = "尚未检查更新"
    @Published private(set) var errorMessage: String?

    private let defaults: UserDefaults
    private let manifestDefaultsKey = "HeZhang.UpdateManifestURL"
    private var activeDownloader: IPADownloadDelegate?
    private var downloadSession: URLSession?
    private var manifestURLValue: String
    private var sourceGeneration = 0

    var manifestURLString: String {
        get { manifestURLValue }
        set {
            guard newValue != manifestURLValue else { return }
            sourceGeneration &+= 1
            manifestURLValue = newValue
            defaults.set(newValue, forKey: manifestDefaultsKey)
            availableUpdate = nil
            shouldPresentUpdate = false
            activeDownloader?.cancel()
            errorMessage = nil
            discardDownloadedIPA()
            statusMessage = newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "尚未配置更新源"
                : "更新源已保存"
        }
    }

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
    }

    var currentBuild: Int {
        Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0") ?? 0
    }

    init(userDefaults: UserDefaults = .standard) {
        defaults = userDefaults
        let bundledURL = Bundle.main.infoDictionary?["UpdateManifestURL"] as? String ?? ""
        manifestURLValue = userDefaults.string(forKey: manifestDefaultsKey) ?? bundledURL
    }

    func resetManifestURLToDefault() {
        let bundledURL = Bundle.main.infoDictionary?["UpdateManifestURL"] as? String ?? ""
        manifestURLString = bundledURL
    }

    func checkForUpdates(silent: Bool) async {
        guard !isChecking, !isDownloading else { return }
        isChecking = true
        errorMessage = nil
        statusMessage = "正在检查更新…"
        defer { isChecking = false }
        let generation = sourceGeneration

        do {
            let source = manifestURLString.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !source.isEmpty else { throw UpdateFailure.missingSource }
            guard let sourceURL = URL(string: source), isHTTPSURL(sourceURL) else {
                throw UpdateFailure.invalidHTTPSURL
            }

            var request = URLRequest(url: sourceURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
            request.httpMethod = "GET"
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 20
            configuration.timeoutIntervalForResource = 30
            configuration.waitsForConnectivity = false
            let redirectDelegate = HTTPSOnlyRedirectDelegate()
            let manifestSession = URLSession(configuration: configuration, delegate: redirectDelegate, delegateQueue: nil)
            defer { manifestSession.invalidateAndCancel() }
            let (bytes, response) = try await manifestSession.bytes(for: request, delegate: redirectDelegate)
            guard let http = response as? HTTPURLResponse else {
                throw UpdateFailure.invalidHTTPResponse
            }
            guard (200..<300).contains(http.statusCode) else {
                throw UpdateFailure.httpStatus(http.statusCode)
            }
            guard isHTTPSURL(response.url) else { throw UpdateFailure.invalidHTTPResponse }
            if response.expectedContentLength > 256 * 1024 { throw UpdateFailure.manifestTooLarge }

            var data = Data()
            data.reserveCapacity(response.expectedContentLength > 0
                ? min(Int(response.expectedContentLength), 32 * 1024)
                : 4 * 1024)
            for try await byte in bytes {
                try Task.checkCancellation()
                data.append(byte)
                guard data.count <= 256 * 1024 else { throw UpdateFailure.manifestTooLarge }
            }
            guard generation == sourceGeneration else { return }

            let manifest: UpdateManifest
            do {
                manifest = try JSONDecoder().decode(UpdateManifest.self, from: data)
            } catch {
                throw UpdateFailure.invalidManifest
            }
            try validate(manifest)

            guard let remoteVersion = NumericVersion(manifest.version),
                  let installedVersion = NumericVersion(currentVersion) else {
                throw UpdateFailure.invalidManifest
            }
            let isNewer = remoteVersion > installedVersion
                || (remoteVersion == installedVersion && manifest.build > currentBuild)
            guard isNewer else {
                availableUpdate = nil
                shouldPresentUpdate = false
                discardDownloadedIPA()
                statusMessage = "已是最新版本（\(currentVersion)）"
                return
            }

            guard let requiredOS = NumericVersion(manifest.minimumOSVersion) else {
                throw UpdateFailure.invalidManifest
            }
            let system = ProcessInfo.processInfo.operatingSystemVersion
            guard let installedOS = NumericVersion("\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)") else {
                throw UpdateFailure.invalidManifest
            }
            guard installedOS >= requiredOS else {
                availableUpdate = nil
                shouldPresentUpdate = false
                discardDownloadedIPA()
                let message = UpdateFailure.operatingSystemTooOld(manifest.minimumOSVersion).localizedDescription
                statusMessage = message
                if !silent { errorMessage = message }
                return
            }

            discardDownloadedIPA()
            availableUpdate = manifest
            shouldPresentUpdate = true
            statusMessage = "发现新版本 \(manifest.version)（\(manifest.build)）"
        } catch is CancellationError {
            guard generation == sourceGeneration else { return }
            statusMessage = "更新检查已取消"
        } catch {
            guard generation == sourceGeneration else { return }
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            statusMessage = message
            if !silent { errorMessage = message }
        }
    }

    @discardableResult
    func downloadUpdate() async throws -> URL {
        guard !isDownloading else { throw UpdateFailure.downloadUnavailable }
        try Task.checkCancellation()
        guard let manifest = availableUpdate,
              let url = URL(string: manifest.downloadURL), isHTTPSURL(url) else {
            throw UpdateFailure.downloadUnavailable
        }

        isDownloading = true
        downloadProgress = 0
        errorMessage = nil
        statusMessage = "正在下载 IPA…"
        let generation = sourceGeneration

        do {
            let result = try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
                let delegate = IPADownloadDelegate(
                        expectedSHA256: manifest.sha256,
                        expectedSizeBytes: manifest.sizeBytes,
                        progress: { [weak self] received, expected in
                            Task { @MainActor in
                                guard let self, generation == self.sourceGeneration else { return }
                                self.downloadProgress = expected > 0
                                    ? min(1, max(0, Double(received) / Double(expected)))
                                    : nil
                            }
                        },
                        completion: { [weak self] downloadResult in
                            Task { @MainActor in
                                guard let self else {
                                    continuation.resume(throwing: CancellationError())
                                    return
                                }
                                self.activeDownloader = nil
                                self.downloadSession?.finishTasksAndInvalidate()
                                self.downloadSession = nil
                                self.isDownloading = false
                                self.downloadProgress = nil
                                guard generation == self.sourceGeneration else {
                                    if case let .success(fileURL) = downloadResult {
                                        try? FileManager.default.removeItem(at: fileURL)
                                    }
                                    continuation.resume(throwing: CancellationError())
                                    return
                                }
                                switch downloadResult {
                                case let .success(fileURL):
                                    self.downloadedIPAURL = fileURL
                                    self.statusMessage = "IPA 已下载并通过 ZIP 结构检查，可分享到签名工具。"
                                    continuation.resume(returning: fileURL)
                                case let .failure(error):
                                    if Self.isCancellation(error) {
                                        self.statusMessage = "下载已取消"
                                        continuation.resume(throwing: CancellationError())
                                    } else {
                                        let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                                        self.statusMessage = message
                                        self.errorMessage = message
                                        continuation.resume(throwing: error)
                                    }
                                }
                            }
                        }
                    )
                    let configuration = URLSessionConfiguration.ephemeral
                    configuration.timeoutIntervalForRequest = 60
                    configuration.timeoutIntervalForResource = 30 * 60
                    configuration.waitsForConnectivity = false
                    let delegateQueue = OperationQueue()
                    delegateQueue.maxConcurrentOperationCount = 1
                    delegateQueue.qualityOfService = .utility
                    let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: delegateQueue)
                    let task = session.downloadTask(with: url)
                    self.activeDownloader = delegate
                    self.downloadSession = session
                    delegate.start(task)
                }
            } onCancel: {
                Task { @MainActor [weak self] in self?.cancelDownload() }
            }
            return result
        } catch {
            if generation == sourceGeneration && Self.isCancellation(error) {
                statusMessage = "下载已取消"
            }
            throw error
        }
    }

    func cancelDownload() {
        activeDownloader?.cancel()
    }

    func dismissUpdate() {
        shouldPresentUpdate = false
    }

    private func discardDownloadedIPA() {
        if let downloadedIPAURL {
            try? FileManager.default.removeItem(at: downloadedIPAURL)
            self.downloadedIPAURL = nil
        }
    }

    private func validate(_ manifest: UpdateManifest) throws {
        guard !manifest.version.isEmpty,
              NumericVersion(manifest.version) != nil,
              manifest.build >= 0,
              manifest.build < 10_000_000,
              NumericVersion(manifest.minimumOSVersion) != nil,
              !manifest.releaseNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              manifest.releaseNotes.count <= 20_000,
              manifest.sha256.map({
                  $0.utf8.count == 64 && $0.utf8.allSatisfy {
                      (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
                  }
              }) ?? true,
              manifest.sizeBytes.map({ $0 > 0 && $0 <= Int64(2_147_483_648) }) ?? true,
              let downloadURL = URL(string: manifest.downloadURL), isHTTPSURL(downloadURL) else {
            throw UpdateFailure.invalidManifest
        }
    }

    private static func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        return (error as? URLError)?.code == .cancelled
    }
}

private final class IPADownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let cancellationLock = NSLock()
    private var cancellationRequested = false
    private let expectedSHA256: String?
    private let expectedSizeBytes: Int64?
    private let progressHandler: (Int64, Int64) -> Void
    private let completionHandler: (Result<URL, Error>) -> Void
    private var task: URLSessionDownloadTask?
    private var stagedFile: URL?
    private var stagingError: Error?
    private var didComplete = false

    init(
        expectedSHA256: String?,
        expectedSizeBytes: Int64?,
        progress: @escaping (Int64, Int64) -> Void,
        completion: @escaping (Result<URL, Error>) -> Void
    ) {
        self.expectedSHA256 = expectedSHA256?.lowercased()
        self.expectedSizeBytes = expectedSizeBytes
        progressHandler = progress
        completionHandler = completion
    }

    func start(_ task: URLSessionDownloadTask) {
        cancellationLock.lock()
        self.task = task
        let cancelled = cancellationRequested
        cancellationLock.unlock()
        if cancelled { task.cancel() }
        task.resume()
    }

    func cancel() {
        cancellationLock.lock()
        cancellationRequested = true
        let currentTask = task
        cancellationLock.unlock()
        currentTask?.cancel()
    }

    private func checkCancellation() throws {
        cancellationLock.lock()
        let cancelled = cancellationRequested
        cancellationLock.unlock()
        if cancelled { throw CancellationError() }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard isHTTPSURL(request.url) else {
            stagingError = UpdateFailure.invalidHTTPResponse
            completionHandler(nil)
            task.cancel()
            return
        }
        completionHandler(request)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let maximum = Int64(2 * 1024 * 1024 * 1024)
        if let response = downloadTask.response as? HTTPURLResponse,
           !(200..<300).contains(response.statusCode) {
            stagingError = UpdateFailure.httpStatus(response.statusCode)
            downloadTask.cancel()
            return
        }
        if totalBytesWritten > maximum || totalBytesExpectedToWrite > maximum {
            stagingError = UpdateFailure.downloadTooLarge
            downloadTask.cancel()
            return
        }
        if let expectedSizeBytes,
           (totalBytesWritten > expectedSizeBytes
            || (totalBytesExpectedToWrite > 0 && totalBytesExpectedToWrite != expectedSizeBytes)) {
            stagingError = UpdateFailure.integrityMismatch
            downloadTask.cancel()
            return
        }
        progressHandler(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        guard let response = downloadTask.response as? HTTPURLResponse,
              (200..<300).contains(response.statusCode),
              isHTTPSURL(response.url) else {
            stagingError = UpdateFailure.invalidHTTPResponse
            return
        }
        if response.expectedContentLength > 2 * 1024 * 1024 * 1024 {
            stagingError = UpdateFailure.downloadTooLarge
            return
        }
        if let expectedSizeBytes, response.expectedContentLength > 0,
           response.expectedContentLength != expectedSizeBytes {
            stagingError = UpdateFailure.integrityMismatch
            return
        }

        do {
            let fileManager = FileManager.default
            let cache = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            let directory = cache.appendingPathComponent("HeZhangUpdateDownloads", isDirectory: true)
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let destination = directory.appendingPathComponent(UUID().uuidString).appendingPathExtension("ipa")
            do {
                try checkCancellation()
                try fileManager.copyItem(at: location, to: destination)
                try Self.validateZIP(destination)
                try checkCancellation()
                try Self.validateIntegrity(
                    destination,
                    expectedSHA256: expectedSHA256,
                    expectedSizeBytes: expectedSizeBytes,
                    checkCancellation: { try self.checkCancellation() }
                )
                try checkCancellation()
                stagedFile = destination
            } catch {
                try? fileManager.removeItem(at: destination)
                throw error
            }
        } catch {
            stagingError = error
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard !didComplete else { return }
        didComplete = true
        session.finishTasksAndInvalidate()
        var completionError = stagingError ?? error
        do { try checkCancellation() } catch { completionError = error }
        if let completionError {
            if let stagedFile { try? FileManager.default.removeItem(at: stagedFile) }
            completionHandler(.failure(completionError))
        } else if let stagedFile {
            completionHandler(.success(stagedFile))
        } else {
            completionHandler(.failure(UpdateFailure.invalidIPA))
        }
    }

    /// Runs only on the serial URLSession delegate queue, never on MainActor.
    private static func validateIntegrity(
        _ url: URL,
        expectedSHA256: String?,
        expectedSizeBytes: Int64?,
        checkCancellation: () throws -> Void
    ) throws {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        if let expectedSizeBytes, Int64(size) != expectedSizeBytes {
            throw UpdateFailure.integrityMismatch
        }
        guard let expectedSHA256 else { return }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty {
            try checkCancellation()
            hasher.update(data: chunk)
        }
        let actual = hasher.finalize().map { String(format: "%02x", Int($0)) }.joined()
        guard actual == expectedSHA256 else { throw UpdateFailure.integrityMismatch }
    }

    /// Validates a bounded ZIP central directory and the required IPA app manifest.
    private static func validateZIP(_ url: URL) throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let fileSize = attributes[.size] as? NSNumber,
              fileSize.int64Value >= 22,
              fileSize.int64Value <= 2 * 1024 * 1024 * 1024 else {
            throw UpdateFailure.downloadTooLarge
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard let header = try handle.read(upToCount: 4),
              header == Data([0x50, 0x4b, 0x03, 0x04]) else {
            throw UpdateFailure.invalidIPA
        }
        let size = fileSize.uint64Value
        let tailLength = min(fileSize.intValue, 65_557)
        let tailStart = size - UInt64(tailLength)
        try handle.seek(toOffset: tailStart)
        guard let tail = try handle.read(upToCount: tailLength), tail.count >= 22 else {
            throw UpdateFailure.invalidIPA
        }
        var endOffset: Int?
        for offset in stride(from: tail.count - 22, through: 0, by: -1) {
            if read32(tail, offset) == 0x06054b50,
               tail.count - offset == 22 + Int(read16(tail, offset + 20)) {
                endOffset = offset
                break
            }
        }
        guard let endOffset,
              read16(tail, endOffset + 4) == 0,
              read16(tail, endOffset + 6) == 0 else {
            throw UpdateFailure.invalidIPA
        }
        let entries = Int(read16(tail, endOffset + 10))
        let centralSize = UInt64(read32(tail, endOffset + 12))
        let centralOffset = UInt64(read32(tail, endOffset + 16))
        guard entries > 0,
              read16(tail, endOffset + 8) == UInt16(entries),
              centralSize >= 46,
              centralOffset + centralSize <= tailStart + UInt64(endOffset) else {
            throw UpdateFailure.invalidIPA
        }
        try handle.seek(toOffset: centralOffset)
        var consumed: UInt64 = 0
        var foundAppManifest = false
        for _ in 0..<entries {
            guard consumed + 46 <= centralSize,
                  let entry = try handle.read(upToCount: 46), entry.count == 46,
                  read32(entry, 0) == 0x02014b50 else {
                throw UpdateFailure.invalidIPA
            }
            let nameLength = Int(read16(entry, 28))
            let extraLength = Int(read16(entry, 30))
            let commentLength = Int(read16(entry, 32))
            let remainingLength = nameLength + extraLength + commentLength
            guard nameLength > 0, consumed + 46 + UInt64(remainingLength) <= centralSize,
                  let nameData = try handle.read(upToCount: nameLength), nameData.count == nameLength,
                  let name = String(data: nameData, encoding: .utf8) else {
                throw UpdateFailure.invalidIPA
            }
            let components = name.split(separator: "/", omittingEmptySubsequences: false)
            guard !components.contains(".."), !name.hasPrefix("/"), !name.contains("\\") else {
                throw UpdateFailure.invalidIPA
            }
            if components.count == 3, components[0] == "Payload",
               components[1].hasSuffix(".app"), components[2] == "Info.plist" {
                foundAppManifest = true
            }
            consumed += 46 + UInt64(remainingLength)
            try handle.seek(toOffset: centralOffset + consumed)
        }
        guard foundAppManifest, consumed == centralSize else { throw UpdateFailure.invalidIPA }
    }

    private static func read16(_ data: Data, _ offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private static func read32(_ data: Data, _ offset: Int) -> UInt32 {
        UInt32(read16(data, offset)) | (UInt32(read16(data, offset + 2)) << 16)
    }
}

private final class HTTPSOnlyRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(isHTTPSURL(request.url) ? request : nil)
    }
}
