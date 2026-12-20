#!/usr/bin/env python3
"""Executable contracts for Codex rules, skills, and verification policy."""

from __future__ import annotations

import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest


SUBPROCESS_TIMEOUT_SECONDS = 15
PROJECT_ROOT = Path(__file__).resolve().parents[2]
RULES_PATH = PROJECT_ROOT / ".codex" / "rules" / "project.rules"
SKILLS_ROOT = PROJECT_ROOT / ".agents" / "skills"
VERIFY_SCRIPT = SKILLS_ROOT / "verify-project" / "scripts" / "verify.sh"
CLASSIFIER_PATH = (
    SKILLS_ROOT / "verify-project" / "scripts" / "classify_warnings.py"
)


def load_warning_classifier():
    spec = importlib.util.spec_from_file_location("classify_warnings", CLASSIFIER_PATH)
    if spec is None or spec.loader is None:
        raise RuntimeError("Warning classifier could not be loaded")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


WARNING_CLASSIFIER = load_warning_classifier()


# ProjectRuleTests invokes the real Codex CLI policy parser. Run it where the CLI is
# installed; CI intentionally does not install an AI coding tool.
@unittest.skipUnless(shutil.which("codex"), "Codex CLI is not installed")
class ProjectRuleTests(unittest.TestCase):
    def execpolicy_decision(self, *command: str) -> str:
        codex = shutil.which("codex")
        self.assertIsNotNone(codex, "The Codex CLI is required to validate project.rules")
        result = subprocess.run(
            [codex, "execpolicy", "check", "--rules", str(RULES_PATH), *command],
            check=False,
            capture_output=True,
            cwd=PROJECT_ROOT,
            text=True,
            timeout=SUBPROCESS_TIMEOUT_SECONDS,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        output = json.loads(result.stdout)
        return output["decision"]

    def test_inspection_and_canonical_build_are_allowed(self) -> None:
        commands = (
            (("git", "status", "--short"), "allow"),
            (
                (
                    "xcodebuild",
                    "-project",
                    "PaginationAndAsyncImages.xcodeproj",
                    "-scheme",
                    "PaginationAndAsyncImages",
                    "-destination",
                    "generic/platform=iOS Simulator",
                    "build",
                ),
                "allow",
            ),
        )
        for command, expected in commands:
            with self.subTest(command=command):
                self.assertEqual(self.execpolicy_decision(*command), expected)

    def test_commit_and_discarding_commands_are_forbidden(self) -> None:
        commands = (
            ("git", "commit", "-m", "maintenance"),
            ("git", "reset", "--hard", "HEAD"),
            ("git", "clean", "-fdx"),
            ("git", "restore", "--source=HEAD", "--staged", "--worktree", "."),
        )
        for command in commands:
            with self.subTest(command=command):
                self.assertEqual(self.execpolicy_decision(*command), "forbidden")

    def test_remote_publication_requires_approval(self) -> None:
        self.assertEqual(
            self.execpolicy_decision("git", "push", "origin", "main"),
            "prompt",
        )


class SkillStructureTests(unittest.TestCase):
    def test_every_project_skill_has_valid_frontmatter(self) -> None:
        skill_directories = sorted(path for path in SKILLS_ROOT.iterdir() if path.is_dir())
        self.assertEqual(
            [path.name for path in skill_directories],
            ["next-step", "review-change", "verify-project"],
        )
        for directory in skill_directories:
            with self.subTest(skill=directory.name):
                skill_file = directory / "SKILL.md"
                self.assertTrue(skill_file.is_file())
                source = skill_file.read_text(encoding="utf-8")
                match = re.match(r"\A---\n(?P<header>.*?)\n---\n", source, re.DOTALL)
                self.assertIsNotNone(match, "SKILL.md must start with YAML frontmatter")
                header = match.group("header")
                name_match = re.search(r"(?m)^name:\s*(\S+)\s*$", header)
                description_match = re.search(
                    r"(?m)^description:\s*(\S.*)\s*$",
                    header,
                )
                self.assertIsNotNone(name_match)
                self.assertEqual(name_match.group(1), directory.name)
                self.assertIsNotNone(description_match)

    def test_optional_skill_interface_metadata_has_required_fields(self) -> None:
        for metadata_path in sorted(SKILLS_ROOT.glob("*/agents/openai.yaml")):
            with self.subTest(metadata=metadata_path):
                source = metadata_path.read_text(encoding="utf-8")
                self.assertRegex(source, r"(?m)^interface:\s*$")
                self.assertRegex(source, r"(?m)^\s+display_name:\s*\".+\"\s*$")
                self.assertRegex(source, r"(?m)^\s+short_description:\s*\".+\"\s*$")
                self.assertRegex(source, r"(?m)^\s+default_prompt:\s*\".+\"\s*$")

    def test_verification_scripts_are_structurally_valid(self) -> None:
        self.assertTrue(os.access(VERIFY_SCRIPT, os.X_OK))
        bash_check = subprocess.run(
            ["/bin/bash", "-n", str(VERIFY_SCRIPT)],
            check=False,
            capture_output=True,
            text=True,
            timeout=SUBPROCESS_TIMEOUT_SECONDS,
        )
        self.assertEqual(bash_check.returncode, 0, bash_check.stderr)
        compile(CLASSIFIER_PATH.read_text(encoding="utf-8"), str(CLASSIFIER_PATH), "exec")


class WarningClassificationTests(unittest.TestCase):
    def test_only_documented_external_diagnostics_are_accepted(self) -> None:
        accepted = (
            "warning: appintentsmetadataprocessor: Metadata extraction skipped",
            "DebuggerVersionStore: the selected debugger has no debugger version",
            "xcodebuild [MT] IDELaunchParametersSnapshot: no debugger version",
            "UIAccessibilityLoaderWebShared loaded from WebCore and WebKit bundles",
        )
        unexpected = (
            "warning: Metadata extraction skipped in project generation",
            "warning: no debugger version was provided by app code",
            "IDELaunchParametersSnapshot: app emitted no debugger version warning",
            "warning: UIAccessibilityLoaderWebShared loaded from WebKit",
            "warning: sending main actor-isolated value risks data races",
        )
        for line in accepted:
            with self.subTest(accepted=line):
                self.assertTrue(WARNING_CLASSIFIER.is_accepted_external_warning(line))
        for line in unexpected:
            with self.subTest(unexpected=line):
                self.assertFalse(WARNING_CLASSIFIER.is_accepted_external_warning(line))

    def test_classifier_writes_each_warning_to_exactly_one_output(self) -> None:
        with tempfile.TemporaryDirectory(prefix="codex-warning-tests-") as directory:
            root = Path(directory)
            candidates = root / "candidates.log"
            accepted = root / "accepted.log"
            unexpected = root / "unexpected.log"
            candidates.write_text(
                "warning: appintentsmetadataprocessor: Metadata extraction skipped\n"
                "warning: project warning\n",
                encoding="utf-8",
            )
            WARNING_CLASSIFIER.classify(candidates, accepted, unexpected)
            self.assertIn("appintentsmetadataprocessor", accepted.read_text(encoding="utf-8"))
            self.assertEqual(unexpected.read_text(encoding="utf-8"), "warning: project warning\n")


if __name__ == "__main__":
    unittest.main()
