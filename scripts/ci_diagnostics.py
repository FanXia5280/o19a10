#!/usr/bin/env python3
"""Expose actionable build/test failures with context in public check annotations."""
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
    pattern = re.compile(r'error:|Parsing project spec failed|Unknown Target type|Test Case .+ failed|Testing failed:|Failed to (?:build|launch|install)|Timed out waiting', re.I)
    for path in args.logs:
        if not path.is_file():
            continue
        lines = path.read_text(errors='replace').splitlines()
        matches = [i for i, line in enumerate(lines) if pattern.search(line)]
        # One annotation per failure keeps the original error and preceding UI actions
        # together; GitHub otherwise truncates a flood of one-line annotations.
        for index in matches[:8]:
            if lines[index] in seen:
                continue
            seen.add(lines[index])
            context = '\n'.join(lines[max(0, index - 10):min(len(lines), index + 3)])[:16000]
            escaped = context.replace('%', '%25').replace('\r', '%0D').replace('\n', '%0A')
            print(f'::{args.level} title={path.name}:{index + 1}::{escaped}')
        cases = [line for line in lines if re.search(r'Test Case .+ (?:passed|failed)', line)]
        if cases:
            summary = '\n'.join(cases[-12:])[:16000]
            escaped = summary.replace('%', '%25').replace('\r', '%0D').replace('\n', '%0A')
            print(f'::notice title={path.name} test results::{escaped}')
        if not matches:
            print('\n'.join(lines[-15:]))
        print(f'{path.name}: inspected {len(lines)} log lines, {len(matches)} actionable failure matches.')


if __name__ == '__main__':
    main()
