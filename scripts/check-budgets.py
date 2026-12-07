#!/usr/bin/env python3
"""Loosening a gate budget in scripts/quality.json needs a written reason.

Compares quality.json at <base> with the working tree. A loosened budget (lower coverage, higher size/time/CPU/
memory budget, a removed banned term, a newly allowed import) fails unless a commit in <base>..HEAD has a
`Budget-Reason: …` line (or BUDGET_REASON is set for an uncommitted change).
Usage: check-budgets.py <repo-root> <base-ref>
"""

import json
import os
import subprocess
import sys
from pathlib import Path

FILE = "scripts/quality.json"
HIGHER_IS_STRICTER = ("coverage.",)
NEUTRAL = {"idleSampleSeconds"}


def git(root, *args):
    return subprocess.run(["git", "-C", str(root), *args], capture_output=True, text=True)


def leaves(value, prefix=""):
    if isinstance(value, dict):
        for key, child in value.items():
            yield from leaves(child, f"{prefix}{key}.")
    else:
        yield prefix.rstrip("."), value


def loosened(old, new):
    found = []
    new_leaves = dict(leaves(new))
    for key, before in leaves(old):
        after = new_leaves.get(key)
        if key in NEUTRAL:
            continue
        if isinstance(before, (int, float)):
            if not isinstance(after, (int, float)):
                found.append(f"{key} removed (was {before})")
            elif key.startswith(HIGHER_IS_STRICTER) and after < before:
                found.append(f"{key} lowered {before} → {after}")
            elif not key.startswith(HIGHER_IS_STRICTER) and after > before:
                found.append(f"{key} raised {before} → {after}")
        elif isinstance(before, list):
            after = after if isinstance(after, list) else []
            if key == "bannedTerms":
                found += [f"bannedTerms: removed {t!r}" for t in before if t not in after]
            else:
                found += [f"{key}: newly allowed {t!r}" for t in after if t not in before]
    for key, after in new_leaves.items():
        if key.startswith("allowedImports.") and key not in dict(leaves(old)):
            found.append(f"{key}: new module allow-list {after}")
    return found


def main() -> int:
    root, base = Path(sys.argv[1]).resolve(), sys.argv[2]
    shown = git(root, "show", f"{base}:{FILE}")
    if shown.returncode != 0:
        print(f"budgets: no {FILE} at {base}; nothing to compare")
        return 0
    changes = loosened(json.loads(shown.stdout), json.loads((root / FILE).read_text()))
    if not changes:
        print(f"budgets: no budget loosened since {base}")
        return 0
    log = git(root, "log", "--format=%B", f"{base}..HEAD").stdout
    reasons = [line for line in log.splitlines() if line.strip().lower().startswith("budget-reason:")]
    if os.environ.get("BUDGET_REASON"):
        reasons.append(os.environ["BUDGET_REASON"])
    for change in changes:
        print(f"{FILE}: {change}")
    if reasons:
        print(f"budgets: loosened with a reason: {reasons[0].strip()}")
        return 0
    print("budgets: loosened without a reason: add a 'Budget-Reason: …' line to the commit message")
    return 1


if __name__ == "__main__":
    sys.exit(main())
