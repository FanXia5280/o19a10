import Foundation
import XCTest
@testable import HeZhangUpdateCore

final class UpdateContractTests: XCTestCase {
    func testTrailingZeroVersionComponentsAreEqual() throws {
        let a = try XCTUnwrap(NumericVersion("1"))
        let b = try XCTUnwrap(NumericVersion("1.0.0"))
        XCTAssertEqual(a, b)
        XCTAssertFalse(a < b)
        XCTAssertFalse(b < a)
    }

    func testVersionsCompareNumericallyNotLexically() throws {
        XCTAssertLessThan(try XCTUnwrap(NumericVersion("1.9.9")), try XCTUnwrap(NumericVersion("1.10.0")))
        XCTAssertLessThan(try XCTUnwrap(NumericVersion("2.99.99")), try XCTUnwrap(NumericVersion("10.0.0")))
        XCTAssertGreaterThan(try XCTUnwrap(NumericVersion("1.0.1")), try XCTUnwrap(NumericVersion("1.0")))
    }

    func testInvalidVersionsAreRejected() {
        for value in ["", "v1.0.0", "1..0", ".1", "1.", "-1.0", "１.0", "1.0-beta", "1.2.3.4.5", String(repeating: "9", count: 100)] {
            XCTAssertNil(NumericVersion(value), "Accepted invalid version: \(value)")
        }
    }

    func testMinimumOSComparisonIncludesPatchComponent() throws {
        XCTAssertLessThan(try XCTUnwrap(NumericVersion("17.0")), try XCTUnwrap(NumericVersion("17.0.1")))
        XCTAssertEqual(try XCTUnwrap(NumericVersion("26.0.0")), try XCTUnwrap(NumericVersion("26.0")))
    }

    func testHTTPSURLAcceptsPublicReleaseAddresses() {
        XCTAssertTrue(isHTTPSURL(URL(string: "https://github.com/example/project/releases/latest/download/update.json")))
        XCTAssertTrue(isHTTPSURL(URL(string: "https://release-assets.githubusercontent.com/app.ipa?token=ephemeral")))
    }

    func testURLRejectsOtherSchemesMissingHostAndCredentials() {
        XCTAssertFalse(isHTTPSURL(nil))
        for value in ["http://example.com/app.ipa", "file:///tmp/app.ipa", "https:///app.ipa", "https://user:password@example.com/app.ipa", "ftp://example.com"] {
            XCTAssertFalse(isHTTPSURL(URL(string: value)), "Accepted unsafe URL: \(value)")
        }
    }

    func testManifestDecodesOptionalIntegrityFieldsAsAbsent() throws {
        let data = Data(#"{"version":"1.0.1","build":2,"minimumOSVersion":"17.0","downloadURL":"https://example.com/app.ipa","releaseNotes":"新版本"}"#.utf8)
        let manifest = try JSONDecoder().decode(UpdateManifest.self, from: data)
        XCTAssertNil(manifest.sha256)
        XCTAssertNil(manifest.sizeBytes)
        XCTAssertNil(manifest.publishedAt)
        XCTAssertEqual(manifest.id, "1.0.1+2")
    }

    func testManifestDecodesIntegrityAndIntegerBuild() throws {
        let hash = String(repeating: "a", count: 64)
        let object: [String: Any] = ["version": "1.0.1", "build": 123, "minimumOSVersion": "17.0", "downloadURL": "https://example.com/app.ipa", "releaseNotes": "新版本", "sha256": hash, "sizeBytes": 1024]
        let manifest = try JSONDecoder().decode(UpdateManifest.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(manifest.sha256, hash)
        XCTAssertEqual(manifest.sizeBytes, 1024)
        XCTAssertEqual(manifest.build, 123)
    }

    func testManifestRejectsNonIntegerBuildAndMissingDownload() throws {
        let base: [String: Any] = ["version": "1.0.1", "build": "2", "minimumOSVersion": "17.0", "downloadURL": "https://example.com/app.ipa", "releaseNotes": "新版本"]
        XCTAssertThrowsError(try JSONDecoder().decode(UpdateManifest.self, from: JSONSerialization.data(withJSONObject: base)))
        var incomplete = base
        incomplete["build"] = 2
        incomplete.removeValue(forKey: "downloadURL")
        XCTAssertThrowsError(try JSONDecoder().decode(UpdateManifest.self, from: JSONSerialization.data(withJSONObject: incomplete)))
    }

    func testIntegrityErrorIsUserVisibleAndLocalized() {
        XCTAssertTrue(UpdateFailure.integrityMismatch.localizedDescription.contains("SHA-256"))
        XCTAssertTrue(UpdateFailure.invalidIPA.localizedDescription.contains("IPA"))
    }
}
