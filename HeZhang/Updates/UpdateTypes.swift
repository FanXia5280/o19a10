import Foundation

/// Release manifest fields shared by the app and contract tests.
struct UpdateManifest: Decodable, Equatable, Identifiable, Sendable {
    let version: String
    let build: Int
    let minimumOSVersion: String
    let downloadURL: String
    let releaseNotes: String
    let publishedAt: String?
    let sha256: String?
    let sizeBytes: Int64?

    var id: String { "\(version)+\(build)" }
}

enum UpdateFailure: LocalizedError {
    case missingSource
    case invalidHTTPSURL
    case httpStatus(Int)
    case invalidHTTPResponse
    case manifestTooLarge
    case invalidManifest
    case operatingSystemTooOld(String)
    case downloadTooLarge
    case invalidIPA
    case integrityMismatch
    case downloadUnavailable

    var errorDescription: String? {
        switch self {
        case .missingSource:
            return "尚未配置更新源。请在设置中填写 HTTPS manifest 地址。"
        case .invalidHTTPSURL:
            return "更新地址无效。manifest 和 IPA 地址必须使用 HTTPS，且不能包含用户名或密码。"
        case let .httpStatus(code):
            return "更新服务器返回 HTTP \(code)，请稍后重试。"
        case .invalidHTTPResponse:
            return "更新服务器返回了无效响应，或重定向到了非 HTTPS 地址。"
        case .manifestTooLarge:
            return "更新信息文件超过 256 KB 大小限制。"
        case .invalidManifest:
            return "更新信息不完整或格式无效，请检查更新源。"
        case let .operatingSystemTooOld(version):
            return "此版本需要 iOS \(version) 或更新版本。"
        case .downloadTooLarge:
            return "IPA 文件为空或超过 2 GB，下载已取消。"
        case .invalidIPA:
            return "下载文件未通过 IPA ZIP 结构检查，请检查更新源。"
        case .integrityMismatch:
            return "IPA 的大小或 SHA-256 与更新信息不一致，请重新下载。"
        case .downloadUnavailable:
            return "当前没有可下载的更新，请重新检查。"
        }
    }
}

/// Bounded ASCII dotted versions. Trailing zero components have equal value.
struct NumericVersion: Comparable {
    let components: [Int]

    init?(_ string: String) {
        guard !string.isEmpty, string.utf8.count <= 32 else { return nil }
        let tokens = string.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(tokens.count) else { return nil }
        var parsed: [Int] = []
        for token in tokens {
            guard !token.isEmpty, token.utf8.count <= 7,
                  token.utf8.allSatisfy({ (48...57).contains($0) }),
                  let value = Int(token) else { return nil }
            parsed.append(value)
        }
        components = parsed
    }

    static func == (lhs: NumericVersion, rhs: NumericVersion) -> Bool {
        for index in 0..<max(lhs.components.count, rhs.components.count) {
            let left = index < lhs.components.count ? lhs.components[index] : 0
            let right = index < rhs.components.count ? rhs.components[index] : 0
            if left != right { return false }
        }
        return true
    }

    static func < (lhs: NumericVersion, rhs: NumericVersion) -> Bool {
        for index in 0..<max(lhs.components.count, rhs.components.count) {
            let left = index < lhs.components.count ? lhs.components[index] : 0
            let right = index < rhs.components.count ? rhs.components[index] : 0
            if left != right { return left < right }
        }
        return false
    }
}

func isHTTPSURL(_ url: URL?) -> Bool {
    guard let url,
          url.scheme?.lowercased() == "https",
          let host = url.host, !host.isEmpty,
          url.user == nil, url.password == nil else { return false }
    return true
}
