#!/usr/bin/env python3
"""Docs must not lie about the repository: every repo path and `make` target they name in backticks must exist.

Checks tracked Markdown plus the local, untracked assistant instructions (CLAUDE.md / AGENTS.md) when present.
eval/ is skipped: its records describe the repository as it was when they were written.
Usage: check-docs.py <repo-root>
"""

import re
import subprocess
import sys
from pathlib import Path

PATH_ROOTS = ("Sources/", "Tests/", "scripts/", "docs/", "Support/", ".github/", ".githooks/")
PLACEHOLDER = re.compile(r"[<>*{}…]")


def main() -> int:
    root = Path(sys.argv[1]).resolve()
    tracked = subprocess.run(
        ["git", "-C", str(root), "ls-files", "*.md"], capture_output=True, text=True, check=True
    ).stdout.split()
    tracked = [f for f in tracked if not f.startswith("eval/")]
    files = sorted(set(tracked) | {f for f in ("CLAUDE.md", "AGENTS.md") if (root / f).is_file()})
    targets = set(re.findall(r"^([a-z][a-z-]*):", (root / "Makefile").read_text(), re.M))
    problems = []
    for name in files:
        for number, line in enumerate((root / name).read_text().splitlines(), 1):
            for code in re.findall(r"`([^`]+)`", line):
                for target in re.findall(r"(?:^|\s)make ([a-z][a-z-]*)", code):
                    if target not in targets:
                        problems.append(f"{name}:{number}: `make {target}` is not a Makefile target")
                path = code.strip().split()[0].rstrip(".,;:")
                if path.startswith(PATH_ROOTS) and not PLACEHOLDER.search(path) and not (root / path).exists():
                    problems.append(f"{name}:{number}: `{path}` does not exist")
    for problem in problems:
        print(problem)
    if problems:
        print(f"docs: {len(problems)} stale reference(s): fix the doc or delete the sentence")
        return 1
    print(f"docs: {len(files)} file(s), every path and make target exists")
    return 0


if __name__ == "__main__":
    sys.exit(main())
