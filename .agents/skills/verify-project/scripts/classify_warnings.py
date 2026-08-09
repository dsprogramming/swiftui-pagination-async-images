#!/usr/bin/env python3
"""Classify only the external diagnostics accepted by maintained documentation."""

from __future__ import annotations

from pathlib import Path
import sys


def is_accepted_external_warning(line: str) -> bool:
    lowered = line.lower()
    metadata_warning = (
        "metadata extraction skipped" in lowered
        and ("appintents" in lowered or "appintentsmetadataprocessor" in lowered)
    )
    debugger_warning = (
        "debuggerversionstore" in lowered
        or (
            "idelaunchparameterssnapshot" in lowered
            and lowered.rstrip().endswith(": no debugger version")
        )
    )
    accessibility_warning = all(
        marker in lowered
        for marker in ("uiaccessibilityloaderwebshared", "webcore", "webkit")
    )
    return metadata_warning or debugger_warning or accessibility_warning


def classify(input_path: Path, accepted_path: Path, unexpected_path: Path) -> None:
    accepted: list[str] = []
    unexpected: list[str] = []
    for line in input_path.read_text(encoding="utf-8").splitlines():
        if not line:
            continue
        if is_accepted_external_warning(line):
            accepted.append(line)
        else:
            unexpected.append(line)

    accepted_path.write_text(
        "".join(f"{line}\n" for line in accepted),
        encoding="utf-8",
    )
    unexpected_path.write_text(
        "".join(f"{line}\n" for line in unexpected),
        encoding="utf-8",
    )


def main(arguments: list[str]) -> int:
    if len(arguments) != 3:
        print(
            "usage: classify_warnings.py INPUT ACCEPTED_OUTPUT UNEXPECTED_OUTPUT",
            file=sys.stderr,
        )
        return 2
    classify(*(Path(argument) for argument in arguments))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
