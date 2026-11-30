#!/usr/bin/env python3
"""Standard-library tooling for reproducible unsigned IPA and public update manifests."""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import stat
import sys
from urllib.parse import urlsplit
import zipfile

VERSION_RE = re.compile(r"(?:0|[1-9][0-9]{0,4})\.(?:0|[1-9][0-9]{0,4})\.(?:0|[1-9][0-9]{0,4})\Z")
MAX_IPA_BYTES = 2 * 1024**3


def validate_version(value: str) -> str:
    if not VERSION_RE.fullmatch(value):
        raise ValueError("Version must be three numeric components, e.g. 1.0.0, without a v prefix.")
    return value


def validate_https(value: str) -> str:
    parts = urlsplit(value)
    if any(ord(char) < 33 for char in value) or parts.scheme != "https" or not parts.hostname or parts.username or parts.password or parts.fragment:
        raise ValueError("A public HTTPS URL without credentials or a fragment is required.")
    return value


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def bundle_metadata(app: Path) -> dict:
    if app.suffix != ".app" or not app.is_dir():
        raise ValueError("Expected an existing archived .app directory.")
    with (app / "Info.plist").open("rb") as stream:
        info = plistlib.load(stream)
    if "iPhoneOS" not in info.get("CFBundleSupportedPlatforms", []):
        raise ValueError("Refusing to package a simulator application as an installable IPA.")
    validate_version(info["CFBundleShortVersionString"])
    build = str(info["CFBundleVersion"])
    if not build.isascii() or not build.isdecimal() or int(build) <= 0:
        raise ValueError("CFBundleVersion must be a positive integer.")
    executable = info["CFBundleExecutable"]
    if not executable or Path(executable).name != executable or "/" in executable or "\\" in executable:
        raise ValueError("Invalid app executable name.")
    with (app / executable).open("rb") as stream:
        magic = stream.read(4)
    if magic not in (b"\xcf\xfa\xed\xfe", b"\xfe\xed\xfa\xcf", b"\xca\xfe\xba\xbe", b"\xbe\xba\xfe\xca", b"\xca\xfe\xba\xbf"):
        raise ValueError("The app executable is not Mach-O. Xcode archive must succeed first.")
    return info


def package_ipa(app: Path, output: Path) -> Path:
    app = app.resolve(strict=True)
    bundle_metadata(app)
    if output.suffix.lower() != ".ipa":
        raise ValueError("IPA output filename must end in .ipa.")
    output.parent.mkdir(parents=True, exist_ok=True)
    temp = output.with_suffix(".ipa.partial")
    try:
        with zipfile.ZipFile(temp, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
            for path in sorted(app.rglob("*")):
                archive_name = f"Payload/{app.name}/{path.relative_to(app).as_posix()}"
                if path.is_symlink():
                    target = os.readlink(path)
                    # Framework-style relative symlinks are permitted, not pointers out of the bundle.
                    resolved = path.resolve()
                    if not resolved.is_relative_to(app):
                        raise ValueError(f"Symlink escapes app bundle: {path.name}")
                    entry = zipfile.ZipInfo(archive_name)
                    entry.create_system = 3
                    entry.external_attr = (stat.S_IFLNK | 0o777) << 16
                    archive.writestr(entry, target.encode("utf-8"))
                elif path.is_file():
                    archive.write(path, archive_name)
        with zipfile.ZipFile(temp) as archive:
            if archive.testzip() is not None:
                raise ValueError("IPA CRC verification failed.")
        os.replace(temp, output)
    finally:
        if temp.exists():
            temp.unlink()
    return output


def create_manifest(ipa: Path, version: str, build: int, minimum_os: str, download_url: str, notes: str) -> dict:
    validate_version(version)
    if build <= 0 or build > 2_000_000_000:
        raise ValueError("Build must be a positive integer not exceeding 2000000000.")
    if not re.fullmatch(r"[0-9]{1,3}\.[0-9]{1,3}(?:\.[0-9]{1,3})?", minimum_os):
        raise ValueError("Minimum OS must be numeric, e.g. 17.0.")
    validate_https(download_url)
    size = ipa.stat().st_size
    if size < 22 or size > MAX_IPA_BYTES:
        raise ValueError("IPA must be a nonempty ZIP file at most 2 GiB.")
    with zipfile.ZipFile(ipa) as archive:
        info_paths = [name for name in archive.namelist() if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist", name)]
        if len(info_paths) != 1:
            raise ValueError("IPA must contain exactly one application bundle.")
        info = plistlib.loads(archive.read(info_paths[0]))
        if info.get("CFBundleShortVersionString") != version or str(info.get("CFBundleVersion")) != str(build):
            raise ValueError("Manifest version/build does not match the packaged application.")
    if not notes.strip():
        raise ValueError("Release notes must not be empty.")
    return {
        "version": version,
        "build": build,
        "minimumOSVersion": minimum_os,
        "downloadURL": download_url,
        "releaseNotes": notes.strip()[:20000],
        "publishedAt": datetime.now(timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z"),
        "sha256": sha256_file(ipa),
        "sizeBytes": size,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    package = sub.add_parser("package", help="Package a real unsigned iPhoneOS .app archive")
    package.add_argument("--app", type=Path, required=True)
    package.add_argument("--output", type=Path, required=True)
    manifest = sub.add_parser("manifest", help="Create update.json for a published IPA")
    manifest.add_argument("--ipa", type=Path, required=True)
    manifest.add_argument("--version", required=True)
    manifest.add_argument("--build", type=int, required=True)
    manifest.add_argument("--minimum-os", default="17.0")
    manifest.add_argument("--download-url", required=True)
    manifest.add_argument("--notes", type=Path, required=True)
    manifest.add_argument("--output", type=Path, required=True)
    args = parser.parse_args(argv)
    try:
        if args.action == "package":
            result = package_ipa(args.app, args.output)
            print(f"Packaged unsigned IPA: {result}")
        else:
            data = create_manifest(args.ipa, args.version, args.build, args.minimum_os, args.download_url, args.notes.read_text(encoding="utf-8"))
            args.output.parent.mkdir(parents=True, exist_ok=True)
            args.output.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
            print(f"Manifest written: {args.output}; SHA256 {data['sha256']}")
        return 0
    except (OSError, ValueError, KeyError, zipfile.BadZipFile, plistlib.InvalidFileException) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
