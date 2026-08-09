#!/usr/bin/env python3
"""Contract tests for the repository-scoped Codex lifecycle hooks."""

from __future__ import annotations

from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from typing import Any


SUBPROCESS_TIMEOUT_SECONDS = 10


def git_root(cwd: Path) -> Path:
    result = subprocess.run(
        ["git", "rev-parse", "--show-toplevel"],
        check=True,
        capture_output=True,
        cwd=cwd,
        text=True,
        timeout=SUBPROCESS_TIMEOUT_SECONDS,
    )
    return Path(result.stdout.strip()).resolve()


PROJECT_ROOT = git_root(Path(__file__).resolve().parent)
HOOKS_CONFIG_PATH = PROJECT_ROOT / ".codex" / "hooks.json"
PRE_HOOK_PATH = PROJECT_ROOT / ".codex" / "hooks" / "pre_tool_use_policy.py"
POST_HOOK_PATH = PROJECT_ROOT / ".codex" / "hooks" / "post_edit_check.py"


def pre_tool_payload(command: str, cwd: Path) -> dict[str, Any]:
    return {
        "session_id": "test-session",
        "transcript_path": None,
        "cwd": str(cwd),
        "hook_event_name": "PreToolUse",
        "model": "test-model",
        "permission_mode": "default",
        "turn_id": "test-turn",
        "tool_name": "Bash",
        "tool_use_id": "test-tool-use",
        "tool_input": {"command": command},
    }


def post_tool_payload(cwd: Path) -> dict[str, Any]:
    return {
        "session_id": "test-session",
        "transcript_path": None,
        "cwd": str(cwd),
        "hook_event_name": "PostToolUse",
        "model": "test-model",
        "permission_mode": "default",
        "turn_id": "test-turn",
        "tool_name": "apply_patch",
        "tool_use_id": "test-tool-use",
        "tool_input": {"command": "*** Begin Patch\n*** End Patch"},
        "tool_response": "Done!",
    }


class HookRepositoryTestCase(unittest.TestCase):
    def setUp(self) -> None:
        self.temporary_directory = tempfile.TemporaryDirectory(prefix="codex-hook-tests-")
        self.temporary_root = Path(self.temporary_directory.name)
        self.repository = self.temporary_root / "repository with spaces"
        self.repository.mkdir()
        self.home = self.temporary_root / "test home"
        self.home.mkdir()
        self.environment = os.environ.copy()
        self.environment.update(
            {
                "GIT_CONFIG_GLOBAL": os.devnull,
                "GIT_CONFIG_NOSYSTEM": "1",
                "GIT_OPTIONAL_LOCKS": "0",
                "GIT_TERMINAL_PROMPT": "0",
                "HOME": str(self.home),
                "LC_ALL": "C",
            }
        )
        self.run_git("init", "--quiet")

        hooks_directory = self.repository / ".codex" / "hooks"
        hooks_directory.mkdir(parents=True)
        shutil.copy2(HOOKS_CONFIG_PATH, self.repository / ".codex" / "hooks.json")
        shutil.copy2(PRE_HOOK_PATH, hooks_directory / PRE_HOOK_PATH.name)
        shutil.copy2(POST_HOOK_PATH, hooks_directory / POST_HOOK_PATH.name)
        self.pre_hook = hooks_directory / PRE_HOOK_PATH.name
        self.post_hook = hooks_directory / POST_HOOK_PATH.name

        self.tracked_file = self.repository / "tracked.txt"
        self.tracked_file.write_text("baseline\n", encoding="utf-8")
        self.run_git("add", "--", self.tracked_file.name)
        self.nested_directory = self.repository / "nested"
        self.nested_directory.mkdir()

    def tearDown(self) -> None:
        self.temporary_directory.cleanup()

    def run_git(self, *arguments: str, check: bool = True) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["git", *arguments],
            check=check,
            capture_output=True,
            cwd=self.repository,
            env=self.environment,
            text=True,
            timeout=SUBPROCESS_TIMEOUT_SECONDS,
        )

    def run_script(
        self,
        script: Path,
        raw_input: str,
        cwd: Path | None = None,
    ) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(script)],
            check=False,
            capture_output=True,
            cwd=cwd or self.repository,
            env=self.environment,
            input=raw_input,
            text=True,
            timeout=SUBPROCESS_TIMEOUT_SECONDS,
        )

    def run_pre(
        self,
        command: str,
        cwd: Path | None = None,
    ) -> subprocess.CompletedProcess[str]:
        execution_directory = cwd or self.repository
        return self.run_script(
            self.pre_hook,
            json.dumps(pre_tool_payload(command, execution_directory)),
            execution_directory,
        )

    def run_post(self, cwd: Path | None = None) -> subprocess.CompletedProcess[str]:
        execution_directory = cwd or self.repository
        return self.run_script(
            self.post_hook,
            json.dumps(post_tool_payload(execution_directory)),
            execution_directory,
        )

    def assert_silent_success(self, result: subprocess.CompletedProcess[str]) -> None:
        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stdout, "")
        self.assertEqual(result.stderr, "")

    def assert_pre_denial(
        self,
        result: subprocess.CompletedProcess[str],
    ) -> dict[str, Any]:
        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stderr, "")
        self.assertTrue(result.stdout.endswith("\n"))
        output = json.loads(result.stdout)
        self.assertEqual(set(output), {"hookSpecificOutput"})
        specific_output = output["hookSpecificOutput"]
        self.assertEqual(
            set(specific_output),
            {"hookEventName", "permissionDecision", "permissionDecisionReason"},
        )
        self.assertEqual(specific_output["hookEventName"], "PreToolUse")
        self.assertEqual(specific_output["permissionDecision"], "deny")
        self.assertIsInstance(specific_output["permissionDecisionReason"], str)
        self.assertTrue(specific_output["permissionDecisionReason"].strip())
        return output

    def assert_post_feedback(
        self,
        result: subprocess.CompletedProcess[str],
    ) -> dict[str, Any]:
        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stderr, "")
        output = json.loads(result.stdout)
        self.assertEqual(set(output), {"decision", "reason", "hookSpecificOutput"})
        self.assertEqual(output["decision"], "block")
        self.assertTrue(output["reason"].strip())
        specific_output = output["hookSpecificOutput"]
        self.assertEqual(set(specific_output), {"hookEventName", "additionalContext"})
        self.assertEqual(specific_output["hookEventName"], "PostToolUse")
        self.assertTrue(specific_output["additionalContext"].strip())
        return output

    def repository_snapshot(self) -> tuple[dict[str, tuple[str, bytes]], str, str, str]:
        files: dict[str, tuple[str, bytes]] = {}
        for path in sorted(self.repository.rglob("*")):
            if ".git" in path.relative_to(self.repository).parts:
                continue
            relative_path = str(path.relative_to(self.repository))
            if path.is_symlink():
                files[relative_path] = ("symlink", os.readlink(path).encode())
            elif path.is_file():
                files[relative_path] = ("file", path.read_bytes())
        status = self.run_git("status", "--short", "--untracked-files=all").stdout
        unstaged = self.run_git("diff", "--binary").stdout
        staged = self.run_git("diff", "--cached", "--binary").stdout
        return files, status, unstaged, staged


class HookConfigurationTests(unittest.TestCase):
    def test_hooks_json_declares_only_requested_synchronous_command_hooks(self) -> None:
        with HOOKS_CONFIG_PATH.open("rb") as config_file:
            configuration = json.load(config_file)

        self.assertEqual(set(configuration), {"description", "hooks"})
        self.assertEqual(set(configuration["hooks"]), {"PreToolUse", "PostToolUse"})
        expectations = {
            "PreToolUse": ("^Bash$", "pre_tool_use_policy.py"),
            "PostToolUse": ("^apply_patch$", "post_edit_check.py"),
        }
        for event_name, (matcher, script_name) in expectations.items():
            with self.subTest(event=event_name):
                groups = configuration["hooks"][event_name]
                self.assertEqual(len(groups), 1)
                self.assertEqual(set(groups[0]), {"matcher", "hooks"})
                self.assertEqual(groups[0]["matcher"], matcher)
                self.assertEqual(len(groups[0]["hooks"]), 1)
                handler = groups[0]["hooks"][0]
                self.assertEqual(
                    set(handler),
                    {"type", "command", "timeout", "statusMessage"},
                )
                self.assertEqual(handler["type"], "command")
                self.assertEqual(handler["timeout"], 10)
                self.assertIn("$(git rev-parse --show-toplevel)", handler["command"])
                self.assertIn(script_name, handler["command"])

        serialized_configuration = json.dumps(configuration)
        for prohibited_value in (
            "SessionStart",
            "Stop",
            "SessionEnd",
            '"type": "prompt"',
            '"type": "agent"',
            '"async"',
            "analytics",
            "network",
        ):
            with self.subTest(prohibited_value=prohibited_value):
                self.assertNotIn(prohibited_value, serialized_configuration)

    def test_config_toml_has_no_inline_hook_declarations(self) -> None:
        configuration = (PROJECT_ROOT / ".codex" / "config.toml").read_text(encoding="utf-8")
        self.assertNotRegex(configuration, r"(?m)^\s*\[\[?hooks(?:[.\]])")


class PreToolUsePolicyTests(HookRepositoryTestCase):
    def test_safe_commands_make_no_hook_decision(self) -> None:
        safe_commands = (
            "git status --short",
            "git diff --check",
            "pwd",
            "git clean -n",
            "git clean --dry-run --force",
            "git checkout feature-branch",
            "git add -- .codex/hooks.json",
            'git add -- "folder/a file.swift"',
            "git add -- one.swift two.swift",
            "git push origin main",
            "rm -rf build",
            'echo "a quoted ; separator"',
            "echo '$(git add -A)'",
            "echo '`git reset --hard`'",
            "echo inspection && git status --short",
        )
        for command in safe_commands:
            with self.subTest(command=command):
                self.assert_silent_success(self.run_pre(command))

    def test_repository_wide_staging_forms_are_denied(self) -> None:
        blocked_commands = (
            "git add .",
            "git add ./",
            "git add -A",
            "git add -Av",
            "git add --all",
            "git add --all=ignored",
            "git add -- :/",
            "git add -- *",
            "git stage --all",
            f'git -C "{self.repository}" add -A',
            "command git add .",
            "env LC_ALL=C git add -A",
            "/usr/bin/git add .",
            "git add -u",
            "git add --pathspec-from-file paths.txt",
            "git add -A -- one.swift",
            "git add -- ':(glob)**'",
            "git add -- ':(top,glob)**/*.swift'",
            "git add -- .codex",
        )
        for command in blocked_commands:
            with self.subTest(command=command):
                self.assert_pre_denial(self.run_pre(command))

    def test_discarding_git_commands_are_denied(self) -> None:
        blocked_commands = (
            "git reset --hard",
            "git reset --hard HEAD",
            "git reset -q HEAD --hard",
            f'git -C "{self.repository}" reset --hard HEAD',
            "git clean",
            "git clean -f",
            "git clean -fdx",
            "git clean --force -d",
            "git clean -i",
            "git -c clean.requireForce=false clean",
            "git checkout -- tracked.txt",
            'git checkout HEAD -- "file with spaces.swift"',
            f'git -C "{self.repository}" checkout -- tracked.txt',
            "git checkout --force HEAD",
            "git checkout -f HEAD",
            "git restore tracked.txt",
            "git restore --source=HEAD --staged --worktree .",
            "git commit -m maintenance",
        )
        for command in blocked_commands:
            with self.subTest(command=command):
                self.assert_pre_denial(self.run_pre(command))

    def test_dry_run_clean_option_combinations_are_allowed(self) -> None:
        for command in ("git clean -nfdx", "git clean --dry-run --force -d", "git clean -h"):
            with self.subTest(command=command):
                self.assert_silent_success(self.run_pre(command))

    def test_recursive_deletion_of_protected_resolved_targets_is_denied(self) -> None:
        root_link = self.repository / "repository-root-link"
        root_link.symlink_to(self.repository, target_is_directory=True)
        blocked_commands = (
            "rm -rf /",
            f'rm -r -f "{self.home}"',
            f'rm --recursive --force "{self.repository}"',
            "rm -rf .",
            f'rm -Rf "{self.repository}/"',
            f'/bin/rm "{self.repository}" -rf',
            f'rm -rf -- "{self.repository}"',
            f'rm -rf build "{self.repository}"',
            'rm -rf "$HOME"',
            'rm -rf "${HOME}"',
            "rm -rf ~",
            'rm -rf "$PWD"',
            f'rm -rf "{root_link}"',
            "rm -rf ..",
        )
        for command in blocked_commands:
            with self.subTest(command=command):
                self.assert_pre_denial(self.run_pre(command))

    def test_recursive_deletion_resolves_targets_from_a_repository_subdirectory(self) -> None:
        self.assert_pre_denial(self.run_pre("rm -rf ..", self.nested_directory))
        self.assert_silent_success(self.run_pre("rm -rf cache", self.nested_directory))

    def test_compound_directory_change_cannot_hide_repository_ancestor_deletion(self) -> None:
        self.assert_pre_denial(self.run_pre("cd nested && rm -rf .."))

    def test_unresolved_recursive_deletion_target_is_denied(self) -> None:
        for command in ('rm -rf "$BUILD_DIRECTORY"', "rm -rf 'build/*'"):
            with self.subTest(command=command):
                self.assert_pre_denial(self.run_pre(command))

    def test_non_recursive_deletion_is_outside_this_hook_policy(self) -> None:
        self.assert_silent_success(self.run_pre(f'rm -f "{self.repository}"'))

    def test_compound_and_nested_shell_commands_cannot_hide_blocked_operations(self) -> None:
        blocked_commands = (
            "echo ok; git reset --hard",
            "git status && git add .",
            "false || git clean -fdx",
            "printf x | git checkout -- tracked.txt",
            "printf x |& git add -A",
            "pwd & git reset --hard",
            "(git add -A)",
            "{ git add --all; }",
            "pwd\ngit reset --hard",
            "sh -c 'git add -A'",
            'bash -lc "git add ."',
            "eval 'git clean -fdx'",
            'echo "$(git add -A)"',
            "echo `git reset --hard`",
            'printf "%s" "$(sh -c \'git clean -fdx\')"',
            "sh -c 'git restore --source=HEAD --worktree .'",
        )
        for command in blocked_commands:
            with self.subTest(command=command):
                self.assert_pre_denial(self.run_pre(command))

    def test_malformed_shell_syntax_fails_closed(self) -> None:
        for command in ("git add -- 'unterminated", 'echo "$(git add -A"'):
            with self.subTest(command=command):
                self.assert_pre_denial(self.run_pre(command))

    def test_malformed_and_incomplete_json_fail_closed(self) -> None:
        valid_payload = pre_tool_payload("git status", self.repository)
        malformed_inputs = (
            "",
            "{",
            "[]",
            '"git reset --hard"',
            '{}{}',
            '{"hook_event_name":"PreToolUse","hook_event_name":"PostToolUse"}',
            json.dumps({}),
            json.dumps({**valid_payload, "hook_event_name": "PostToolUse"}),
            json.dumps({**valid_payload, "tool_name": "apply_patch"}),
            json.dumps({**valid_payload, "tool_input": None}),
            json.dumps({**valid_payload, "tool_input": {}}),
            json.dumps({**valid_payload, "tool_input": {"command": 42}}),
            json.dumps({**valid_payload, "tool_input": {"command": "  "}}),
        )
        for raw_input in malformed_inputs:
            with self.subTest(raw_input=raw_input):
                result = self.run_script(self.pre_hook, raw_input)
                self.assert_pre_denial(result)

    def test_missing_git_root_fails_closed(self) -> None:
        outside_repository = self.temporary_root / "outside repository"
        outside_repository.mkdir()
        result = self.run_script(
            self.pre_hook,
            json.dumps(pre_tool_payload("git status", outside_repository)),
            outside_repository,
        )
        self.assert_pre_denial(result)

    def test_denied_command_does_not_mutate_repository(self) -> None:
        before = self.repository_snapshot()
        self.assert_pre_denial(self.run_pre("git reset --hard"))
        self.assertEqual(self.repository_snapshot(), before)

    def test_repeated_invocations_are_stateless_and_deterministic(self) -> None:
        with ThreadPoolExecutor(max_workers=4) as executor:
            results = list(executor.map(lambda _: self.run_pre("git add -A"), range(8)))
        outputs = {result.stdout for result in results}
        self.assertEqual(len(outputs), 1)
        for result in results:
            self.assert_pre_denial(result)


class PostToolUseCheckTests(HookRepositoryTestCase):
    def test_clean_diff_exits_silently_from_repository_subdirectory(self) -> None:
        self.assert_silent_success(self.run_post(self.nested_directory))

    def test_whitespace_error_returns_actionable_feedback_without_mutation(self) -> None:
        self.tracked_file.write_text("trailing whitespace   \n", encoding="utf-8")
        before = self.repository_snapshot()
        output = self.assert_post_feedback(self.run_post(self.nested_directory))
        self.assertIn("git diff --check", output["reason"])
        self.assertIn("tracked.txt:1", output["hookSpecificOutput"]["additionalContext"])
        self.assertIn("trailing whitespace", output["hookSpecificOutput"]["additionalContext"])
        self.assertEqual(self.repository_snapshot(), before)

    def test_missing_git_root_returns_actionable_feedback(self) -> None:
        outside_repository = self.temporary_root / "outside repository"
        outside_repository.mkdir()
        result = self.run_script(
            self.post_hook,
            json.dumps(post_tool_payload(outside_repository)),
            outside_repository,
        )
        output = self.assert_post_feedback(result)
        self.assertIn("Git root", output["reason"])


class DeclaredHandlerIntegrationTests(HookRepositoryTestCase):
    def declared_command(self, event_name: str) -> str:
        with (self.repository / ".codex" / "hooks.json").open("rb") as config_file:
            configuration = json.load(config_file)
        return configuration["hooks"][event_name][0]["hooks"][0]["command"]

    def run_declared_handler(
        self,
        event_name: str,
        payload: dict[str, Any],
        cwd: Path,
    ) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["/bin/zsh", "-lc", self.declared_command(event_name)],
            check=False,
            capture_output=True,
            cwd=cwd,
            env=self.environment,
            input=json.dumps(payload),
            text=True,
            timeout=SUBPROCESS_TIMEOUT_SECONDS,
        )

    def test_declared_pre_handler_runs_from_a_nested_path_with_spaces(self) -> None:
        result = self.run_declared_handler(
            "PreToolUse",
            pre_tool_payload("git add -A", self.nested_directory),
            self.nested_directory,
        )
        self.assert_pre_denial(result)

    def test_declared_post_handler_runs_from_a_nested_path_with_spaces(self) -> None:
        result = self.run_declared_handler(
            "PostToolUse",
            post_tool_payload(self.nested_directory),
            self.nested_directory,
        )
        self.assert_silent_success(result)


if __name__ == "__main__":
    unittest.main()
