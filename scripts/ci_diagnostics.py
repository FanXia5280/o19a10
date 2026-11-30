#!/usr/bin/env python3
"""Expose actual build/test failure lines as readable GitHub check annotations."""
from __future__ import annotations

import argparse
from pathlib import Path
import re


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--level', choices=('warning', 'error'), default='error')
    parser.add_argument('logs', nargs='+', type=Path)
    args = parser.parse_args()
    seen: set[str] = set()
    for path in args.logs:
        if not path.is_file():
            continue
        lines = path.read_text(errors='replace').splitlines()
        matches = [i for i, line in enumerate(lines) if re.search(
            r'error:|failed|timed out|XCTAssert|Assertion Failure|Testing failed|Failed to', line, re.I
        )]
        selected = set()
        for index in matches[-35:]:
            selected.update(range(max(0, index - 3), index + 1))
        if not selected:
            selected.update(range(max(0, len(lines) - 15), len(lines)))
        for index in sorted(selected):
            text = lines[index].strip()[:2200]
            if text and text not in seen:
                seen.add(text)
                escaped = text.replace('%', '%25').replace('\r', '%0D').replace('\n', '%0A')
                print(f'::{args.level} title={path.name}::{escaped}')
        print(f'{path.name}: inspected {len(lines)} log lines, {len(matches)} failure matches.')


if __name__ == '__main__':
    main()
