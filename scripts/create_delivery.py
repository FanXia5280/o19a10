"""Bundle source only. Never includes credentials, local tools, builds or a fake IPA."""
from pathlib import Path
import hashlib
import zipfile

ROOT = Path(__file__).resolve().parents[1]
INCLUDE = ["HeZhang", "Tests", "AppTests", "UITests", "scripts", "docs", ".github", "README.md", "project.yml", "Package.swift", ".gitignore", ".gitattributes"]


def main():
    target = ROOT / "deliverables"
    target.mkdir(exist_ok=True)
    output = target / "HeZhang-source.zip"
    files = []
    for item in INCLUDE:
        path = ROOT / item
        if not path.exists(): raise FileNotFoundError(path)
        files.extend([path] if path.is_file() else [p for p in path.rglob("*") if p.is_file() and "__pycache__" not in p.parts and p.suffix != ".pyc"])
    with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        for path in sorted(set(files)):
            archive.write(path, "HeZhang/" + path.relative_to(ROOT).as_posix())
    with zipfile.ZipFile(output) as archive:
        if archive.testzip() is not None: raise RuntimeError("Source ZIP CRC check failed")
        assert not any(name.endswith((".ipa", ".p12", ".mobileprovision", ".p8")) for name in archive.namelist())
        assert "HeZhang/.github/workflows/ios.yml" in archive.namelist()
    digest = hashlib.sha256(output.read_bytes()).hexdigest()
    (target / "HeZhang-source.sha256").write_text(f"{digest}  HeZhang-source.zip\n", encoding="utf-8")
    print(f"Source archive: {output}; {len(files)} files; {output.stat().st_size} bytes; SHA256 {digest}")

if __name__ == "__main__": main()
