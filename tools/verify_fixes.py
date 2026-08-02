#!/usr/bin/env python3
"""Verify every Phase-1 fix in tools/fixlist_data.py is PRESENT in the repo.

WHAT: runs each item's deterministic check against the actual files and prints a
PASS/FAIL table. This is the "script that verifies the work against the list" —
the mechanical gate that runs AFTER a fable agent applies the fixes and codex
independently reviews them. Exit 0 iff every check passes.

It is a floor (is the proper-fix construct present?), not a propriety judge —
codex's re-verify is the qualitative half. Both must be satisfied.

RUN:  python3 tools/verify_fixes.py
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
from fixlist_data import FIXES  # noqa: E402


def main() -> int:
    fails = 0
    print(f"Verifying {len(FIXES)} fix-list items against {ROOT}\n")
    for i, fx in enumerate(FIXES, 1):
        try:
            ok, detail = fx["check"](ROOT)
        except Exception as e:  # a check that blows up = fail, not a crash
            ok, detail = False, f"check raised {type(e).__name__}: {e}"
        mark = "PASS" if ok else "FAIL"
        if not ok:
            fails += 1
        line = f"[{mark}] {fx['id']:6} {fx['title']}"
        print(line if ok else f"{line}\n         -> {detail}")
    print()
    if fails:
        print(f"VERIFY-FAIL: {fails}/{len(FIXES)} fix-list items not satisfied")
        return 1
    print(f"VERIFY-PASS: all {len(FIXES)} fix-list items satisfied")
    return 0


if __name__ == "__main__":
    sys.exit(main())
