#!/usr/bin/env python3
"""Optional Swift grammar / YAML checks. Not a replacement for Xcode type checking."""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
LOCAL = ROOT / ".tools/python"
if LOCAL.exists(): sys.path.insert(0, str(LOCAL))


def main():
    try:
        import tree_sitter
        import tree_sitter_swift
        import yaml
    except ImportError:
        print("Install scripts/requirements-validation.txt in an isolated environment first.", file=sys.stderr)
        return 2
    parser = tree_sitter.Parser(tree_sitter.Language(tree_sitter_swift.language()))
    failures = []
    paths = sorted([ROOT / "Package.swift"] + list((ROOT / "HeZhang").rglob("*.swift")) + list((ROOT / "Tests").rglob("*.swift")) + list((ROOT / "AppTests").rglob("*.swift")) + list((ROOT / "UITests").rglob("*.swift")))
    for path in paths:
        data = path.read_bytes()
        tree = parser.parse(data)
        pending = [tree.root_node]
        while pending:
            node = pending.pop()
            if node.type == "ERROR" or node.is_missing:
                failures.append(f"{path.relative_to(ROOT)}:{node.start_point.row + 1}:{node.start_point.column + 1}: {node.type}: {data[node.start_byte:node.end_byte][:100]!r}")
            pending.extend(reversed(node.children))
    class UniqueLoader(yaml.BaseLoader):
        pass
    def unique_mapping(loader, node, deep=False):
        mapping = {}
        for key_node, value_node in node.value:
            key = loader.construct_object(key_node, deep=deep)
            if key in mapping: raise ValueError(f"Duplicate YAML key: {key}")
            mapping[key] = loader.construct_object(value_node, deep=deep)
        return mapping
    UniqueLoader.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, unique_mapping)
    for path in [ROOT / "project.yml", ROOT / ".github/workflows/ios.yml"]:
        try:
            document = yaml.load(path.read_text(encoding="utf-8"), Loader=UniqueLoader)
            assert isinstance(document, dict)
            if path.name == "project.yml":
                assert "HeZhang" in document["targets"]
                assert "HeZhangUITests" in document["targets"]
                assert document["targets"]["HeZhang"]["sources"][1]["buildPhase"] == "resources"
                supported_types = {"application", "bundle.unit-test", "bundle.ui-testing"}
                for target in document["targets"].values():
                    assert target["type"] in supported_types, f"Unsupported Xcode product type: {target['type']}"
                    for source in target.get("sources", []):
                        source_path = source["path"] if isinstance(source, dict) else source
                        assert (ROOT/source_path).exists(), f"Missing Xcode target source: {source_path}"
            else:
                assert "on" in document
                assert "release" in document["jobs"]
        except Exception as exc:
            failures.append(f"{path.relative_to(ROOT)}: {exc}")
    if failures:
        print("\n".join(failures))
        return 1
    print(f"Parsed {len(paths)} Swift files without grammar errors; validated 2 YAML documents and target paths.")
    print("This does NOT type-check Apple frameworks, run XCTest, or produce an IPA. Run macOS CI next.")
    return 0

if __name__ == "__main__": raise SystemExit(main())
