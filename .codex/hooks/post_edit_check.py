#!/usr/bin/env python3
"""Report whitespace errors after apply_patch without changing repository state."""

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
from typing import Any


MAX_DIAGNOSTIC_CHARACTERS = 4_000


def feedback(reason: str, diagnostic: str) -> dict[str, Any]:
    detail = diagnostic.strip() or "No diagnostic output was available."
    if len(detail) > MAX_DIAGNOSTIC_CHARACTERS:
        detail = f"{detail[:MAX_DIAGNOSTIC_CHARACTERS]}\n[diagnostic truncated]"
    return {
        "decision": "block",
        "reason": reason,
        "hookSpecificOutput": {
            "hookEventName": "PostToolUse",
            "additionalContext": detail,
        },
    }


def emit_feedback(reason: str, diagnostic: str) -> None:
    print(json.dumps(feedback(reason, diagnostic), separators=(",", ":"), sort_keys=True))


def git_root() -> tuple[Path | None, str]:
    result = subprocess.run(
        ["git", "rev-parse", "--show-toplevel"],
        check=False,
        capture_output=True,
        cwd=Path.cwd(),
        text=True,
    )
    diagnostic = "\n".join(part.strip() for part in (result.stdout, result.stderr) if part.strip())
    if result.returncode != 0 or not result.stdout.strip():
        return None, diagnostic
    return Path(result.stdout.strip()).resolve(), diagnostic


def main() -> int:
    # Consume the event payload so a closed producer cannot observe a broken pipe.
    sys.stdin.read()
    root, root_diagnostic = git_root()
    if root is None:
        emit_feedback(
            "Post-edit whitespace check could not locate the Git root.",
            root_diagnostic,
        )
        return 0

    result = subprocess.run(
        ["git", "diff", "--check"],
        check=False,
        capture_output=True,
        cwd=root,
        text=True,
    )
    if result.returncode == 0:
        return 0

    diagnostic = "\n".join(part.strip() for part in (result.stdout, result.stderr) if part.strip())
    emit_feedback(
        "git diff --check found whitespace errors; fix them before continuing.",
        diagnostic,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
