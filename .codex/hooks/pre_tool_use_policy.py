#!/usr/bin/env python3
"""Deny narrowly defined destructive Bash commands before Codex runs them."""

from __future__ import annotations

import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys
from typing import Any, Iterable


CONTROL_TOKENS = {
    ";",
    ";;",
    ";&",
    ";;&",
    "&",
    "&&",
    "|",
    "||",
    "|&",
    "(",
    ")",
    "{",
    "}",
}
REDIRECTION_TOKENS = {"<", ">", "<<", ">>", "<<<", "<>", "<&", ">&"}
SHELL_NAMES = {"bash", "dash", "ksh", "sh", "zsh"}
ASSIGNMENT_PATTERN = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*=")


class HookInputError(ValueError):
    """The hook input cannot be trusted as a complete PreToolUse payload."""


def denial(reason: str) -> dict[str, Any]:
    return {
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "deny",
            "permissionDecisionReason": reason,
        }
    }


def emit_denial(reason: str) -> None:
    print(json.dumps(denial(reason), separators=(",", ":"), sort_keys=True))


def reject_duplicate_keys(pairs: list[tuple[str, Any]]) -> dict[str, Any]:
    result: dict[str, Any] = {}
    for key, value in pairs:
        if key in result:
            raise HookInputError(f"Duplicate JSON key: {key}")
        result[key] = value
    return result


def parse_hook_input(raw_input: str) -> str:
    try:
        payload = json.loads(raw_input, object_pairs_hook=reject_duplicate_keys)
    except (json.JSONDecodeError, HookInputError) as error:
        raise HookInputError("Malformed hook input") from error

    if not isinstance(payload, dict):
        raise HookInputError("Hook input must be an object")
    if payload.get("hook_event_name") != "PreToolUse":
        raise HookInputError("Unexpected hook event")
    if payload.get("tool_name") != "Bash":
        raise HookInputError("Unexpected tool name")

    tool_input = payload.get("tool_input")
    if not isinstance(tool_input, dict):
        raise HookInputError("Missing Bash tool input")
    command = tool_input.get("command")
    if not isinstance(command, str) or not command.strip():
        raise HookInputError("Missing Bash command")
    return command


def repository_root() -> Path:
    result = subprocess.run(
        ["git", "rev-parse", "--show-toplevel"],
        check=False,
        capture_output=True,
        cwd=Path.cwd(),
        text=True,
    )
    if result.returncode != 0 or not result.stdout.strip():
        raise HookInputError("Git root could not be resolved")
    return Path(result.stdout.strip()).resolve()


def normalize_unquoted_newlines(command: str) -> str:
    output: list[str] = []
    quote: str | None = None
    escaped = False
    for character in command:
        if escaped:
            output.append(character)
            escaped = False
        elif character == "\\" and quote != "'":
            output.append(character)
            escaped = True
        elif quote is not None:
            output.append(character)
            if character == quote:
                quote = None
        elif character in {"'", '"'}:
            output.append(character)
            quote = character
        elif character in {"\n", "\r"}:
            output.append(";")
        else:
            output.append(character)
    return "".join(output)


def shell_tokens(command: str) -> list[str]:
    lexer = shlex.shlex(
        normalize_unquoted_newlines(command),
        posix=True,
        punctuation_chars=";&|(){}<>",
    )
    lexer.commenters = ""
    lexer.whitespace_split = True
    try:
        return list(lexer)
    except ValueError as error:
        raise HookInputError("Bash command could not be parsed safely") from error


def parenthesized_substitution(command: str, start: int) -> tuple[str, int]:
    index = start + 2
    content_start = index
    depth = 1
    quote: str | None = None
    escaped = False
    while index < len(command):
        character = command[index]
        if escaped:
            escaped = False
        elif character == "\\" and quote != "'":
            escaped = True
        elif quote is not None:
            if character == quote:
                quote = None
        elif character in {"'", '"'}:
            quote = character
        elif character == "(":
            depth += 1
        elif character == ")":
            depth -= 1
            if depth == 0:
                return command[content_start:index], index + 1
        index += 1
    raise HookInputError("Command substitution is incomplete")


def backtick_substitution(command: str, start: int) -> tuple[str, int]:
    index = start + 1
    content_start = index
    escaped = False
    while index < len(command):
        character = command[index]
        if escaped:
            escaped = False
        elif character == "\\":
            escaped = True
        elif character == "`":
            return command[content_start:index], index + 1
        index += 1
    raise HookInputError("Backtick substitution is incomplete")


def command_substitutions(command: str) -> list[str]:
    substitutions: list[str] = []
    index = 0
    quote: str | None = None
    escaped = False
    while index < len(command):
        character = command[index]
        if escaped:
            escaped = False
            index += 1
            continue
        if character == "\\" and quote != "'":
            escaped = True
            index += 1
            continue
        if quote == "'":
            if character == "'":
                quote = None
            index += 1
            continue
        if character == "'" and quote is None:
            quote = "'"
            index += 1
            continue
        if character == '"':
            quote = None if quote == '"' else '"'
            index += 1
            continue
        if character == "$" and index + 1 < len(command) and command[index + 1] == "(":
            substitution, index = parenthesized_substitution(command, index)
            substitutions.append(substitution)
            continue
        if character == "`":
            substitution, index = backtick_substitution(command, index)
            substitutions.append(substitution)
            continue
        index += 1
    return substitutions


def simple_commands(tokens: Iterable[str]) -> Iterable[list[str]]:
    current: list[str] = []
    for token in tokens:
        if token in CONTROL_TOKENS:
            if current:
                yield current
                current = []
        else:
            current.append(token)
    if current:
        yield current


def strip_redirections(tokens: list[str]) -> list[str]:
    stripped: list[str] = []
    index = 0
    while index < len(tokens):
        token = tokens[index]
        if (
            token.isdigit()
            and index + 1 < len(tokens)
            and tokens[index + 1] in REDIRECTION_TOKENS
        ):
            index += 3
        elif token in REDIRECTION_TOKENS:
            index += 2
        else:
            stripped.append(token)
            index += 1
    return stripped


def executable_name(token: str) -> str:
    return Path(token).name


def unwrap_command(tokens: list[str]) -> list[str]:
    remaining = strip_redirections(tokens)
    while remaining and ASSIGNMENT_PATTERN.match(remaining[0]):
        remaining = remaining[1:]

    while remaining:
        name = executable_name(remaining[0])
        if name == "command":
            remaining = remaining[1:]
            while remaining and remaining[0].startswith("-"):
                if remaining[0] == "--":
                    remaining = remaining[1:]
                    break
                remaining = remaining[1:]
        elif name == "env":
            remaining = remaining[1:]
            while remaining:
                token = remaining[0]
                if token == "--":
                    remaining = remaining[1:]
                    break
                if ASSIGNMENT_PATTERN.match(token):
                    remaining = remaining[1:]
                    continue
                if token in {"-u", "--unset", "-C", "--chdir"}:
                    remaining = remaining[2:]
                    continue
                if token.startswith("-"):
                    remaining = remaining[1:]
                    continue
                break
        elif name in {"nohup", "sudo"}:
            remaining = remaining[1:]
            while remaining and remaining[0].startswith("-"):
                token = remaining[0]
                remaining = remaining[1:]
                if token in {"-C", "-D", "-g", "-h", "-p", "-R", "-T", "-u"} and remaining:
                    remaining = remaining[1:]
                if token == "--":
                    break
        else:
            break

        while remaining and ASSIGNMENT_PATTERN.match(remaining[0]):
            remaining = remaining[1:]
    return remaining


def shell_command_argument(tokens: list[str]) -> str | None:
    for index, token in enumerate(tokens[1:], start=1):
        if token == "--":
            continue
        if token.startswith("-") and "c" in token[1:]:
            if index + 1 < len(tokens):
                return tokens[index + 1]
            raise HookInputError("Nested shell command is incomplete")
        if not token.startswith("-"):
            return None
    return None


def git_subcommand(tokens: list[str]) -> tuple[str | None, list[str]]:
    arguments = tokens[1:]
    options_with_values = {
        "-C",
        "-c",
        "--config-env",
        "--exec-path",
        "--git-dir",
        "--namespace",
        "--super-prefix",
        "--work-tree",
    }
    index = 0
    while index < len(arguments):
        token = arguments[index]
        if token == "--":
            index += 1
            break
        if token in options_with_values:
            index += 2
            continue
        if any(token.startswith(f"{option}=") for option in options_with_values if option.startswith("--")):
            index += 1
            continue
        if token.startswith("-"):
            index += 1
            continue
        break

    if index >= len(arguments):
        return None, []
    return arguments[index], arguments[index + 1 :]


def broad_pathspec(pathspec: str, cwd: Path, repo_root: Path) -> bool:
    if pathspec in {".", "./", "*", "**", ":/", ":/*", ":(top)"}:
        return True
    if pathspec.startswith(":"):
        return True
    if any(character in pathspec for character in {"$", "`", "*", "?", "[", "]"}):
        return True
    if pathspec.startswith(":(top)") and pathspec.removeprefix(":(top)") in {"", "*", "**"}:
        return True
    try:
        candidate = Path(os.path.expanduser(pathspec))
        if not candidate.is_absolute():
            candidate = cwd / candidate
        resolved_candidate = candidate.resolve()
        return resolved_candidate == repo_root or resolved_candidate.is_dir()
    except (OSError, RuntimeError):
        return True


def add_policy_reason(arguments: list[str], cwd: Path, repo_root: Path) -> str | None:
    pathspecs: list[str] = []
    update_mode = False
    index = 0
    while index < len(arguments):
        token = arguments[index]
        if token == "--":
            pathspecs.extend(arguments[index + 1 :])
            break
        if token in {"-A", "--all"} or token.startswith("--all="):
            return "Repository-wide staging is blocked; use git add -- with explicit paths."
        if token.startswith("-") and not token.startswith("--") and "A" in token[1:]:
            return "Repository-wide staging is blocked; use git add -- with explicit paths."
        if token in {"-u", "--update"}:
            update_mode = True
            index += 1
            continue
        if token == "--pathspec-from-file" or token.startswith("--pathspec-from-file="):
            return "File-driven staging is blocked; use git add -- with explicit paths."
        if token in {"--chmod"}:
            index += 2
            continue
        if token.startswith("-"):
            index += 1
            continue
        pathspecs.append(token)
        index += 1

    if update_mode and not pathspecs:
        return "Repository-wide tracked-file staging is blocked; name explicit paths."
    if any(broad_pathspec(pathspec, cwd, repo_root) for pathspec in pathspecs):
        return "Repository-wide staging is blocked; use git add -- with explicit paths."
    return None


def clean_policy_reason(arguments: list[str]) -> str | None:
    dry_run = False
    interactive = False
    help_requested = False
    before_separator = True
    for token in arguments:
        if token == "--" and before_separator:
            before_separator = False
            continue
        if not before_separator:
            continue
        if token == "--dry-run":
            dry_run = True
        elif token == "--interactive":
            interactive = True
        elif token == "--help":
            help_requested = True
        elif token.startswith("-") and not token.startswith("--"):
            flags = token[1:]
            dry_run = dry_run or "n" in flags
            interactive = interactive or "i" in flags
            help_requested = help_requested or "h" in flags

    if help_requested or (dry_run and not interactive):
        return None
    return "Destructive git clean is blocked; use git clean --dry-run to inspect."


def git_policy_reason(tokens: list[str], cwd: Path, repo_root: Path) -> str | None:
    subcommand, arguments = git_subcommand(tokens)
    if subcommand in {"add", "stage"}:
        return add_policy_reason(arguments, cwd, repo_root)
    if subcommand == "commit":
        return "git commit is blocked by the repository's Git handoff policy."
    if subcommand == "reset" and any(
        argument == "--hard" or argument.startswith("--hard=") for argument in arguments
    ):
        return "git reset --hard is blocked because it discards working-tree changes."
    if subcommand == "clean":
        return clean_policy_reason(arguments)
    if subcommand == "restore":
        return "git restore is blocked because it can discard working-tree or index changes."
    if subcommand == "checkout" and (
        "--" in arguments
        or any(
            argument in {"-f", "--force"} or argument.startswith("--force=")
            for argument in arguments
        )
    ):
        return "Destructive git checkout is blocked because it can discard working-tree changes."
    return None


def expand_known_target(target: str, cwd: Path) -> Path | None:
    substitutions = {
        "$HOME": str(Path.home()),
        "${HOME}": str(Path.home()),
        "$PWD": str(cwd),
        "${PWD}": str(cwd),
    }
    expanded = target
    for marker, value in substitutions.items():
        if expanded == marker or expanded.startswith(f"{marker}/"):
            expanded = f"{value}{expanded[len(marker):]}"
            break

    if any(character in expanded for character in {"$", "`", "*", "?", "[", "]"}):
        return None
    try:
        path = Path(os.path.expanduser(expanded))
        if not path.is_absolute():
            path = cwd / path
        return path.resolve()
    except (OSError, RuntimeError):
        return None


def rm_policy_reason(tokens: list[str], cwd: Path, repo_root: Path) -> str | None:
    recursive = False
    targets: list[str] = []
    after_separator = False
    for token in tokens[1:]:
        if token == "--" and not after_separator:
            after_separator = True
            continue
        if not after_separator and token == "--recursive":
            recursive = True
            continue
        if not after_separator and token.startswith("--"):
            continue
        if not after_separator and token.startswith("-") and token != "-":
            recursive = recursive or "r" in token[1:] or "R" in token[1:]
            continue
        targets.append(token)

    if not recursive:
        return None
    if not targets:
        return "Recursive deletion without an explicit target is blocked."

    protected_paths = (
        (Path("/").resolve(), "filesystem root"),
        (Path.home().resolve(), "user home"),
        (repo_root, "repository root"),
    )
    for target in targets:
        resolved_target = expand_known_target(target, cwd)
        if resolved_target is None:
            return "Recursive deletion with an unresolved target is blocked."
        for protected_path, label in protected_paths:
            if protected_path == resolved_target or resolved_target in protected_path.parents:
                return f"Recursive deletion of the {label} or one of its ancestors is blocked."
    return None


def command_policy_reason(command: str, cwd: Path, repo_root: Path, depth: int = 0) -> str | None:
    if depth > 8:
        return "Nested shell command is too deep to inspect safely."

    for substitution in command_substitutions(command):
        reason = command_policy_reason(substitution, cwd, repo_root, depth + 1)
        if reason is not None:
            return reason

    for tokens in simple_commands(shell_tokens(command)):
        unwrapped = unwrap_command(tokens)
        if not unwrapped:
            continue
        name = executable_name(unwrapped[0])
        if name in SHELL_NAMES:
            nested_command = shell_command_argument(unwrapped)
            if nested_command is not None:
                reason = command_policy_reason(nested_command, cwd, repo_root, depth + 1)
                if reason is not None:
                    return reason
        elif name == "eval":
            reason = command_policy_reason(" ".join(unwrapped[1:]), cwd, repo_root, depth + 1)
            if reason is not None:
                return reason
        elif name == "git":
            reason = git_policy_reason(unwrapped, cwd, repo_root)
            if reason is not None:
                return reason
        elif name == "rm":
            reason = rm_policy_reason(unwrapped, cwd, repo_root)
            if reason is not None:
                return reason
    return None


def main() -> int:
    try:
        command = parse_hook_input(sys.stdin.read())
        repo_root = repository_root()
        reason = command_policy_reason(command, Path.cwd().resolve(), repo_root)
    except HookInputError:
        emit_denial("Malformed or incomplete PreToolUse input was denied.")
        return 0

    if reason is not None:
        emit_denial(reason)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
