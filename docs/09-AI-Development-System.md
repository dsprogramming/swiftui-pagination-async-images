# AI development system

This project does not contain an AI feature or an OpenAI API integration in the iOS
application. AI is used only as development infrastructure through Codex CLI. The
repository supplies instructions, safety policies, hooks, reusable workflows, specialist
review agents, and offline verification around whichever Codex model the developer
selects.

For the complete operational reference, see
[08 — Codex CLI infrastructure](08-Codex-CLI-Infrastructure.md).

## Model and user-level configuration

The repository does not select:

- an OpenAI model or model provider;
- model reasoning effort;
- API credentials;
- default approval or sandbox policy;
- a named Codex profile;
- MCP servers or plugins.

Those values belong to the developer's user-level Codex configuration, selected profile,
CLI arguments, or current session. The repository adds project-specific behavior only
after the checkout is trusted. Codex configuration and profile behavior are described in
the official OpenAI documentation for
[advanced configuration](https://developers.openai.com/codex/config-advanced).

### Expected sandbox

The repository expects the primary Codex session to use `sandbox_mode = "workspace-write"`
with network access disabled. Those settings come from the developer's user-level
configuration; the repository cannot set them. Because the checks are intentionally
offline, an agent must stop and ask for a restart in the expected sandbox if its session
has broader filesystem or network access. Read-only reviewer subagents remain within
their narrower declared sandbox. The [data](../AGENTS.md#data) and
[sandbox](../AGENTS.md#sandbox) rules are part of the shared agent contract.

## System overview

| Layer | Repository location | Purpose |
|---|---|---|
| Agent instructions | `AGENTS.md` | defines durable development, documentation, testing, language, delegation, and Git policies |
| Project configuration | `.codex/config.toml` | enables hooks and multi-agent support and limits child-agent concurrency |
| Command rules | `.codex/rules/project.rules` | assigns allow, prompt, or forbidden decisions to important command families |
| Lifecycle hooks | `.codex/hooks.json`, `.codex/hooks/` | inspects commands before execution and checks edited whitespace afterward |
| Custom agents | `.codex/agents/` | defines three read-only specialist reviewers |
| Project skills | `.agents/skills/` | packages repeatable implementation, review, and verification workflows |
| Infrastructure tests | `.codex/tests/` | validates hooks, command rules, warning classification, and skill structure |
| CI gate | `.github/workflows/ci.yml` | runs the Codex policy tests and offline verification on GitHub Actions |

## Repository instructions

`AGENTS.md` is the main semantic contract for Codex. It requires:

- English-only documentation, code, tests, commit messages, and chat replies;
- reading maintained documentation before implementation;
- implementing only one requested development-plan step at a time;
- respecting Swift 6, architecture, localization, and test-isolation rules;
- using fake services and stubbed `URLProtocol` rather than the real API in tests;
- keeping specialist reviewers read-only;
- returning explicit Git handoff commands instead of creating commits.

These instructions guide agent reasoning. Command rules, hooks, tests, and sandboxing
provide separate mechanical guardrails.

## Project configuration

The repository-level `.codex/config.toml` contains:

```toml
[features]
hooks = true
multi_agent = true

[agents]
max_concurrent_threads_per_session = 3
```

This enables repository hooks and explicitly bounded delegation. Up to three child
agents may run concurrently; the primary agent is separate and remains responsible for
synthesis, independent validation, and every edit. Enabling multi-agent support does not
by itself authorize delegation beyond the boundaries in `AGENTS.md`.

## Repository trust

The project `.codex` configuration is active only when the checkout is trusted. Trust
must be granted after reviewing `AGENTS.md`, `.codex/`, and `.agents/skills/`.

Repository trust and command-hook trust are separate. Command hooks are trusted by their
content hash. When a hook declaration or command changes, Codex requires the changed
hook to be reviewed and trusted again. `/hooks` shows the discovered hooks and their
trust state.

Trust does not make hooks a complete security boundary. Sandbox policy, approvals,
explicit path checks, tests, and human review remain necessary.

## Command rules

`.codex/rules/project.rules` defines the following decisions:

| Command family | Decision |
|---|---|
| Read-only Git inspection such as `status`, `diff`, `log`, and `show` | allowed |
| Exact canonical Xcode build and test commands | allowed |
| `git commit` | forbidden for agents |
| `git push` | requires explicit approval |
| `git reset`, `git clean`, and `git restore` | forbidden |

Rules can be evaluated without executing the command:

```bash
codex execpolicy check --rules .codex/rules/project.rules git status --short
```

## Hooks

The project has two synchronous command hooks. The official lifecycle model is described
in the OpenAI documentation for [Codex hooks](https://developers.openai.com/codex/hooks).

### PreToolUse for Bash

Before a Bash command runs, `.codex/hooks/pre_tool_use_policy.py` parses the structured
tool input and checks the command. It blocks:

- `git commit`;
- repository-wide staging such as `git add .` and `git add -A`;
- directory, wildcard, and Git-magic pathspec staging;
- destructive reset, clean, restore, and checkout operations;
- recursive deletion of the repository, home directory, filesystem root, or an ancestor
  containing one of those paths;
- malformed, unresolved, or unsafe command forms.

An allowed command produces no hook decision. A rejected command returns structured JSON
with `permissionDecision: "deny"`, so the tool does not run.

### PostToolUse for apply_patch

After `apply_patch`, `.codex/hooks/post_edit_check.py` runs:

```bash
git diff --check
```

It remains silent when the diff is clean. If it finds whitespace errors or cannot locate
the Git root, it returns actionable feedback. Because it is a post-tool hook, it cannot
undo an edit that already happened.

There is no `Stop` hook. Complete Xcode verification is intentionally invoked through a
skill instead of running after every turn.

## Project skills

Skills are reusable workflows discovered from `.agents/skills/`. Codex initially loads
their names and descriptions, then reads the complete `SKILL.md` when a skill is used.
This progressive-disclosure model is documented in the official OpenAI
[skills guide](https://developers.openai.com/codex/skills).

### `$next-step`

Implements exactly the first unchecked product-development step, verifies it, updates
only that step, and stops.

```text
Use $next-step to implement the next development-plan step.
```

### `$review-change`

Runs the explicitly requested, read-only three-specialist review workflow. It waits for
every reviewer, validates their evidence, removes duplicate or unsupported findings, and
reports material issues by severity. Implicit invocation is disabled because this is a
comparatively expensive workflow.

```text
Use $review-change to review <baseline>..HEAD.
```

### `$verify-project`

Runs the complete offline repository handoff:

- Git status and whitespace checks;
- Codex hook, rule, warning, and skill tests;
- focused Xcode repository-policy tests;
- canonical build;
- complete unit and UI test suite;
- strict warning classification.

If the fixture-policy gate fails, the workflow stops before the complete suite to avoid
progressing into a potentially live service configuration.

```text
Use $verify-project before the Git handoff.
```

## Custom review agents

The repository defines three specialist agents:

| Agent | Review responsibility |
|---|---|
| `swift_concurrency_reviewer` | Swift 6 isolation, `Sendable`, cancellation, task ownership, dependencies, logging, and warnings |
| `test_isolation_reviewer` | deterministic tests, fake services, `URLProtocol`, UI fixtures, offline enforcement, and regression coverage |
| `documentation_reviewer` | maintained contracts, ADRs, technical debt, localization, scope, and progress accuracy |

Every specialist has `sandbox_mode = "read-only"`. They may inspect files and report
evidence, but they may not edit, stage, commit, request write access, or use external
integrations. The primary agent owns every repair. General custom-agent behavior is
documented in the official OpenAI [subagents guide](https://developers.openai.com/codex/subagents).

The combined three-agent review workflow is referred to as the project's read-only audit
profile. It is a workflow design, not a named Codex `--profile` configuration.

## Verification and security boundary

### What works where

Hooks and rules constrain only the agent runtime that loads them. Scripts and CI are the
shared gates.

| Mechanism | Claude Code | Codex | A person without an agent | CI |
|---|---|---|---|---|
| `permissions` and Claude Code hooks | not configured here | ❌ | ❌ | ❌ |
| `.codex/rules` and Codex hooks | ❌ | ✅ | ❌ | ❌ |
| Scripts (`verify.sh`) and CI | ✅ | ✅ | ✅ | ✅ |

[CLAUDE.md](../CLAUDE.md) imports the shared instructions but adds no Claude Code hooks.
The allow list is not an isolation boundary: an allowed `xcodebuild` can execute a build
phase the agent could edit. The sandbox is the main isolation, with rules and approvals
as further guardrails.

Infrastructure tests cover hook input and output, destructive-command denials, command
rules, warning classification, skill structure, and verification-script syntax. The
complete project workflow is:

```bash
./.agents/skills/verify-project/scripts/verify.sh
```

Hooks and rules are guardrails rather than a complete security system. Some specialized
or hosted tool paths may not pass through the Bash or `apply_patch` matchers. Repository
trust, sandboxing, approval policy, focused tests, Git inspection, and human review are
still required.

## Deliberate omissions

The repository intentionally contains no MCP server, plugin, scheduled automation, AI API
integration, or `Stop` hook. Its only GitHub-hosted automation is the CI workflow that
runs the same offline verification. Local runs need only local Git, Python, Xcode,
Codex CLI, and checked-in project instructions; CI uses those tools on GitHub's macOS
runners. Other external integrations would introduce permissions, credentials,
publication surfaces, or maintenance responsibilities that the project does not
currently require.
