import hashlib
import json
import os
from pathlib import Path
import plistlib
import struct
import sys
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
from release_tools import bundle_metadata, create_manifest, package_ipa, validate_https, validate_version


class ReleaseToolsTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="hezhang-test-")
        self.root = Path(self.temp.name)
        self.app = self.root / "HeZhang.app"
        self.app.mkdir()
        self.info = {
            "CFBundleSupportedPlatforms": ["iPhoneOS"],
            "CFBundleVersion": "8", "CFBundleShortVersionString": "1.0.1",
            "CFBundleExecutable": "HeZhang", "CFBundleIdentifier": "com.hezhang.app",
        }
        self.write_info()
        # This is deliberately a tiny test fixture, NOT an installable application.
        (self.app / "HeZhang").write_bytes(b"\xcf\xfa\xed\xfe" + b"test-fixture" * 30)
        os.chmod(self.app / "HeZhang", 0o755)
        (self.app / "Assets.car").write_bytes(b"fixture")
        self.ipa = self.root / "HeZhang.ipa"

    def tearDown(self): self.temp.cleanup()
    def write_info(self):
        (self.app / "Info.plist").write_bytes(plistlib.dumps(self.info))

    def manifest(self, **overrides):
        args = dict(ipa=self.ipa, version="1.0.1", build=8, minimum_os="17.0",
                    download_url="https://github.com/example/repo/releases/download/v1.0.1/HeZhang.ipa", notes="新的版本")
        args.update(overrides)
        return create_manifest(**args)

    def test_version_validation(self):
        for value in ["1.0.0", "10.12.300", "0.1.0"]:
            self.assertEqual(validate_version(value), value)
        for value in ["v1.0.0", "1.0", "1.0.0-beta", "1.0.0\n", "１.0.0", "1.02.0", "1.$(id).0"]:
            with self.subTest(value=value), self.assertRaises(ValueError): validate_version(value)

    def test_only_https_without_credentials_or_fragment(self):
        self.assertEqual(validate_https("https://example.com/update.json"), "https://example.com/update.json")
        for value in ["http://example.com", "https:///a", "https://user:password@example.com/ipa", "file:///a", "https://example.com/a#fragment", "https://example.com/\nupdate.json"]:
            with self.subTest(value=value), self.assertRaises(ValueError): validate_https(value)

    def test_package_has_payload_and_valid_crc(self):
        package_ipa(self.app, self.ipa)
        with zipfile.ZipFile(self.ipa) as archive:
            self.assertIsNone(archive.testzip())
            self.assertIn("Payload/HeZhang.app/Info.plist", archive.namelist())
            self.assertIn("Payload/HeZhang.app/HeZhang", archive.namelist())
            self.assertEqual(plistlib.loads(archive.read("Payload/HeZhang.app/Info.plist"))["CFBundleVersion"], "8")
            if os.name != "nt":
                self.assertTrue((archive.getinfo("Payload/HeZhang.app/HeZhang").external_attr >> 16) & 0o111)

    def test_rejects_simulator_bundle(self):
        self.info["CFBundleSupportedPlatforms"] = ["iPhoneSimulator"]
        self.write_info()
        with self.assertRaisesRegex(ValueError, "simulator"): package_ipa(self.app, self.ipa)
        self.assertFalse(self.ipa.exists())

    def test_rejects_placeholder_executable(self):
        (self.app / "HeZhang").write_text("not compiled", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "Mach-O"): package_ipa(self.app, self.ipa)

    def test_executable_cannot_escape_bundle(self):
        self.info["CFBundleExecutable"] = "../outside"
        self.write_info()
        with self.assertRaises(ValueError): bundle_metadata(self.app)

    def test_invalid_build_rejected(self):
        self.info["CFBundleVersion"] = "1.0"
        self.write_info()
        with self.assertRaises(ValueError): bundle_metadata(self.app)

    def test_manifest_hash_size_and_required_keys(self):
        package_ipa(self.app, self.ipa)
        data = self.manifest()
        self.assertEqual(data["sha256"], hashlib.sha256(self.ipa.read_bytes()).hexdigest())
        self.assertEqual(data["sizeBytes"], self.ipa.stat().st_size)
        self.assertEqual(data["version"], "1.0.1")
        self.assertEqual(data["build"], 8)
        self.assertTrue(data["publishedAt"].endswith("Z"))
        self.assertEqual(json.loads(json.dumps(data, ensure_ascii=False))["releaseNotes"], "新的版本")

    def test_manifest_rejects_invalid_fields(self):
        package_ipa(self.app, self.ipa)
        for override in [dict(build=0), dict(build=-2), dict(minimum_os="seventeen"), dict(version="1.0.x"), dict(download_url="http://example.com")]:
            with self.subTest(override=override), self.assertRaises(ValueError): self.manifest(**override)

    def test_manifest_matches_the_binary_version_and_requires_notes(self):
        package_ipa(self.app, self.ipa)
        for override in [dict(version="1.0.2"), dict(build=9), dict(notes="   ")]:
            with self.subTest(override=override), self.assertRaises(ValueError): self.manifest(**override)

    def test_manifest_rejects_non_ipa_zip(self):
        with zipfile.ZipFile(self.ipa, "w") as archive: archive.writestr("README.txt", "not an app")
        with self.assertRaises(ValueError): self.manifest()

    def test_generated_resources_are_valid(self):
        assets = ROOT / "HeZhang/Resources/Assets.xcassets"
        for path in assets.rglob("Contents.json"):
            content = json.loads(path.read_text(encoding="utf-8"))
            for entry in content.get("images", []):
                if "filename" in entry: self.assertTrue((path.parent / entry["filename"]).is_file())
        icon = assets / "AppIcon.appiconset/icon-1024.png"
        data = icon.read_bytes()
        self.assertEqual(data[:8], b"\x89PNG\r\n\x1a\n")
        self.assertEqual(struct.unpack(">II", data[16:24]), (1024,1024))
        self.assertEqual(data[25], 2, "App icon must be opaque RGB, not RGBA")

    def test_plists_and_ci_contract(self):
        folder = ROOT / "HeZhang/Resources"
        with (folder / "Info.plist").open("rb") as stream: info = plistlib.load(stream)
        with (folder / "PrivacyInfo.xcprivacy").open("rb") as stream: privacy = plistlib.load(stream)
        self.assertEqual(info["UpdateManifestURL"], "$(UPDATE_MANIFEST_URL)")
        self.assertEqual(info["CFBundleDisplayName"], "合账")
        self.assertFalse(privacy["NSPrivacyTracking"])
        workflow = (ROOT / ".github/workflows/ios.yml").read_text(encoding="utf-8")
        for required in ["macos-15", "swift test", "xcodebuild test", "build_ipa.sh", "--download-url", "contents: read"]:
            self.assertIn(required, workflow)

    @unittest.skipIf(os.name == "nt", "Symlink creation requires extra privileges on Windows")
    def test_symlink_escape_rejected(self):
        outside = self.root / "outside"
        outside.write_text("not part of app")
        (self.app / "leak").symlink_to(outside)
        with self.assertRaisesRegex(ValueError, "escapes"): package_ipa(self.app, self.ipa)
        self.assertFalse(self.ipa.exists())
        self.assertFalse(self.ipa.with_suffix(".ipa.partial").exists())


if __name__ == "__main__": unittest.main()
