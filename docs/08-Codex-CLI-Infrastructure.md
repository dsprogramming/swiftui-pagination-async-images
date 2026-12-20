# Codex CLI infrastructure

This document is the maintained operating guide for the repository-owned Codex CLI
configuration. It describes the checked-in behavior as of Codex CLI 0.147.0; it does
not grant authority beyond [`AGENTS.md`](../AGENTS.md) and does not change the completed
product plan.

The relevant repository surface is deliberately small:

| Path | Responsibility |
|---|---|
| `.codex/config.toml` | enables trusted project hooks and multi-agent support, with at most three child threads |
| `.codex/rules/project.rules` | command decisions for inspection, canonical Xcode verification, publication, commits, and destructive Git families |
| `.codex/hooks.json` | declares one synchronous pre-tool command hook and one synchronous post-tool command hook |
| `.codex/hooks/` | implements fail-closed command inspection and post-edit whitespace feedback |
| `.codex/agents/` | defines the three read-only specialist reviewers |
| `.codex/tests/` | executes hook, rule, warning-classifier, and skill-structure contracts |
| `.agents/skills/` | contains the three repository workflows available to Codex |
| `.github/workflows/ci.yml` | runs the Codex policy tests and offline verification on GitHub, with a manual macOS runner choice and uploaded logs |
| `.github/dependabot.yml` | checks the pinned GitHub Actions weekly; the project has no external Swift packages |
| `.github/pull_request_template.md` | asks every pull request for test evidence and an AI-assistance record |
| `SECURITY.md` | directs vulnerability reports to GitHub's private reporting flow |

Official behavior outside this repository is documented in the Codex
[configuration](https://developers.openai.com/codex/config-advanced),
[CLI reference](https://developers.openai.com/codex/cli/reference),
[hooks guide](https://developers.openai.com/codex/hooks),
[skills guide](https://developers.openai.com/codex/skills), and
[subagents guide](https://developers.openai.com/codex/subagents).

## 1. User-level and repository-level configuration

User-level configuration belongs to the developer, not this repository. It includes
`~/.codex/config.toml`, any selected user profile, credentials, user-installed MCP
servers, plugin marketplaces and plugins, personal feature choices, and the trust entry
for this checkout. These values can affect multiple projects and must not be copied into
the repository when they contain credentials, machine paths, or personal integrations.
Generated shell completion and the corresponding `.zshrc`, Bash, Fish, PowerShell, or
Elvish setup are user-level too. Every developer generates and enables completion on
their own machine; cloning the repository must never edit a shell startup file.

Repository-level configuration is versioned with the project. A trusted Codex session
discovers `.codex/config.toml`, `.codex/hooks.json`, `.codex/rules/`, and
`.codex/agents/` from this checkout, plus project skills under `.agents/skills/`.
The current project config enables only:

- `features.hooks = true`;
- `features.multi_agent = true`;
- `agents.max_concurrent_threads_per_session = 3`.

The thread limit counts children, not the primary agent. It matches the `AGENTS.md`
limit and does not authorize delegation by itself. There is no repository MCP server,
plugin, automation, provider credential, model override, or named CLI profile.

## 2. Repository trust and hook trust

Project configuration is active only for a trusted checkout. Codex stores that choice
at user level using a `projects.<path>.trust_level` entry whose value is `trusted` or
`untrusted`. When the repository is untrusted, Codex skips project `.codex`
configuration, hooks, and rules; user and system configuration still apply.

Trust should be granted only after reviewing `AGENTS.md`, `.codex/`, and
`.agents/skills/`. Then start a new session from this checkout and use `/hooks` to
inspect the discovered command hooks. Repository trust and command-hook trust are
separate: a non-managed command hook is identified by a content hash and must be
trusted before it runs. Editing its declaration or command changes that hash, so Codex
skips the changed hook until the user reviews and trusts it again.

The expected trust process is therefore:

1. Inspect the repository instructions, project config, rules, hook declarations,
   scripts, custom agents, and skills.
2. Mark the exact checkout trusted in the user-level Codex configuration or trust
   prompt.
3. Restart or open a Codex session in the repository.
4. Run `/hooks`, inspect both command handlers, and trust their current hashes.
5. Run the validation commands in section 10 before relying on the infrastructure.

Trust is executable authority, not a statement that hooks are a complete sandbox.

## 3. Settings and configuration precedence

Codex resolves settings from highest to lowest precedence:

1. command-line flags and `-c`/`--config` overrides;
2. trusted project `.codex/config.toml` files, from repository root toward the current
   directory, with the closest project value winning;
3. the selected user profile;
4. user configuration in `~/.codex/config.toml`;
5. system configuration such as `/etc/codex/config.toml`;
6. Codex built-in defaults.

This repository cannot force a user profile and intentionally does not override model,
approval, sandbox, authentication, notification, MCP, or plugin settings. A command-line
override can supersede a project setting for that invocation. Project hooks and rules
are additive policy layers rather than replacements for user or managed policy.

Strict parsing of the current combined configuration can be checked without starting an
interactive session:

```bash
codex app-server --strict-config --listen stdio:// </dev/null
```

Exit status zero means the configuration parsed successfully. This checks syntax and
known keys; it does not prove hook behavior or policy intent. Codex CLI 0.147.0 can emit
remote-control transport shutdown warnings when the stdio server receives immediate
end-of-file, even while `codex features list` reports the removed `remote_control`
feature as disabled. Those CLI-owned shutdown diagnostics do not indicate a strict
configuration failure; preserve them in the audit output and judge parsing by the exit
status. Any non-zero exit remains a failure.

## 4. Project command rules

`.codex/rules/project.rules` makes these decisions:

| Command family | Decision | Boundary |
|---|---|---|
| `git status`, `diff`, `log`, `show`, `rev-parse`, `ls-files` | allow | read-only repository inspection |
| exact canonical build and iPhone Air test commands | allow | only the documented project, scheme, destination, and action |
| `git commit` | forbidden | agents must return a handoff command and never create the commit |
| `git push` | prompt | publication remains an explicit user decision |
| `git reset`, `git clean`, `git restore` | forbidden | these families can discard repository state |

The pre-tool hook adds command-shape checks that rules alone do not express: it blocks
repository-wide staging, destructive checkout forms, and protected recursive deletion.
Neither layer expands the authority granted by `AGENTS.md`.

Use the experimental policy checker to inspect a decision without running the command:

```bash
codex execpolicy check --rules .codex/rules/project.rules git status --short
codex execpolicy check --rules .codex/rules/project.rules git commit -m example
```

The first result is `allow`; the second is `forbidden`. Executable rule regression tests
are part of `.codex/tests/test_infrastructure.py`:

```bash
/usr/bin/python3 -B .codex/tests/test_infrastructure.py ProjectRuleTests
```

## 5. Custom agents and delegation boundaries

Every project custom agent is read-only, has `sandbox_mode = "read-only"`, must cite
repository evidence, must omit style-only findings, and must not edit, stage, commit,
request write access, or use external integrations.

| Agent | Delegated scope | Explicit boundary |
|---|---|---|
| `swift_concurrency_reviewer` | Swift 6 isolation, `Sendable` boundaries, cancellation, task ownership, retained SwiftUI state, dependencies, logging, and compiler/concurrency diagnostics | reviews behavior and architecture; it does not implement fixes |
| `test_isolation_reviewer` | fake and URLProtocol seams, real-network prohibition, asynchronous determinism, UI fixtures, warning policy, and regression coverage | reviews test and affected production behavior; it does not run live integrations or change fixtures |
| `documentation_reviewer` | maintained contracts, ADRs, debt status, localization, progress claims, deferrals, and scope boundaries | reviews behavioral accuracy; it does not rewrite prose or alter checkboxes |

The primary agent owns range resolution, reviewer instructions, deduplication,
independent validation, synthesis, and every edit. `AGENTS.md` permits at most three
children, only for independent read-heavy work, and requires waiting for every requested
reviewer. The `review-change` skill requires exactly these three specialists and keeps
the complete review phase read-only.

### Read-only audit profile

“Read-only audit profile” in this repository means the combined three-agent review
configuration above; it is not a named `--profile` entry. Each custom TOML pins its own
read-only sandbox, while the workflow prevents the primary agent from editing until all
three reports return. After the skill returns, any requested repair is a separate primary
agent phase and must be independently validated.

Use `/agent` during a multi-agent session to inspect active threads, switch the visible
thread, and review specialist progress. Switching does not transfer edit ownership or
relax a specialist's read-only sandbox.

## 6. Hooks: events, input, output, and tests

`.codex/hooks.json` declares synchronous command hooks only. Matching command hooks may
run alongside hooks from other configuration layers; a project hook does not replace a
user or managed hook. Hook commands run with the session working directory.

### PreToolUse for Bash

The `^Bash$` matcher invokes `pre_tool_use_policy.py` before the canonical shell tool.
The script requires a JSON object on standard input with:

- `hook_event_name` equal to `PreToolUse`;
- `tool_name` equal to `Bash`;
- a non-empty string at `tool_input.command`.

It rejects malformed JSON, duplicate keys, incomplete payloads, unsafe shell syntax,
unresolved recursive-delete targets, and excessive nested-shell depth. It examines
compound commands, shell wrappers, `eval`, and command substitutions. Its current
behavior blocks:

- `git commit`;
- `git add -A`, `git add .`, directory staging, wildcard or Git-magic pathspecs, and
  other repository-wide staging forms;
- `git reset --hard`, destructive `git clean` except help or non-interactive dry-run,
  all `git restore`, and checkout with `--force` or a `--` path separator;
- recursive `rm` of the filesystem root, user home, repository root, any ancestor that
  contains one of them, symlinks resolving to them, or unresolved dynamic targets.

On an allowed command it writes nothing and makes no hook decision. On denial it exits
successfully and writes one JSON object containing `hookSpecificOutput`, event name
`PreToolUse`, `permissionDecision: "deny"`, and an actionable reason. The denied tool
does not run.

### PostToolUse for apply_patch

The `^apply_patch$` matcher invokes `post_edit_check.py` after a patch. The script
consumes the event input, resolves the Git root, and runs `git diff --check`. It writes
nothing when the diff is clean. If the root cannot be found or whitespace errors exist,
it writes `decision: "block"`, a reason, and `PostToolUse` additional context capped at
4,000 characters. A post-tool hook cannot undo the patch; its block is feedback that the
agent must address before continuing.

Run the hook contracts directly with:

```bash
/usr/bin/python3 -B .codex/tests/test_hooks.py
```

They use temporary Git repositories, do not execute denied commands, and verify handler
declarations, input/output shapes, fail-closed behavior, nested commands, path
resolution, non-mutation, concurrency, and post-edit diagnostics.

### Hook limitations

Hooks are guardrails, not a complete enforcement boundary. Current Codex supports
command hooks, while prompt/agent hook types and asynchronous hooks are not active.
Some specialized or hosted tool paths do not pass through the canonical Bash or
`apply_patch` matchers. A parser cannot predict every shell or filesystem behavior, and
a PostToolUse hook is necessarily too late to prevent its matched edit. Sandbox,
approval policy, review, explicit path checks, and Git inspection remain necessary.

Use `/hooks` to inspect discovered hooks, trust changed command hashes, or disable a
handler for the current Codex environment. Do not treat disabling a hook as permission
to run a command forbidden by `AGENTS.md`.

## 7. Project skills

Project skills are discovered from `.agents/skills/`. Codex loads their metadata first
and reads the full instructions when explicitly invoked or when an allowed implicit
match applies.

| Skill | Behavior and boundary | Example invocation |
|---|---|---|
| `next-step` | implements exactly the first unchecked product step, verifies it, updates only that step, and stops | `Use $next-step to implement the next development-plan step.` |
| `review-change` | performs the costly read-only three-specialist range review; implicit invocation is disabled | `Use $review-change to review v1.2.0..HEAD.` |
| `verify-project` | runs the complete offline Git, Codex-policy, focused fixture-policy, build, full test, and warning workflow without editing repository files | `Use $verify-project before the Git handoff.` |

In Codex CLI and the IDE extension, `/skills` opens the discovered-skill selector and
typing `$` mentions a skill explicitly. Skill structure and verification-script syntax
are executable contracts:

```bash
/usr/bin/python3 -B .codex/tests/test_infrastructure.py SkillStructureTests
```

## 8. Relevant CLI and interactive commands

These commands act outside or alongside the repository configuration and should be used
with their mutation boundary in mind:

| Command | Actual role |
|---|---|
| `codex doctor` | diagnoses local installation, config, authentication, and runtime health; `--json` emits a redacted machine-readable report |
| `codex update` | checks for and applies the newest CLI version when the installation supports self-update |
| `codex completion zsh` | writes a completion script to standard output; supported shells also include Bash, Fish, PowerShell, and Elvish |
| `codex features list` | reports known feature stages and effective states; `enable` and `disable` update user configuration |
| `codex mcp list` | inspects user-configured MCP servers; `get`, `add`, `remove`, `login`, and `logout` manage those external integrations |
| `codex plugin list` | inspects marketplace plugins; `add`, `remove`, and `marketplace` mutate user config/cache, not this repository |
| `codex execpolicy check --rules …` | experimentally evaluates a command against a rule file without executing it |
| `/hooks` | inspects hook discovery and trust state and permits the user to trust or disable command hooks |
| `/skills` | opens the discovered-skill selector in Codex CLI and the IDE extension; typing `$` explicitly mentions a skill |
| `/agent` | inspects and switches among primary and child-agent threads in a multi-agent session |

`codex doctor` can legitimately report failed network or state-store checks in a
restricted sandbox even when configuration parsing succeeds; read each diagnostic
rather than treating a single environment failure as proof that the repository config
is invalid. `update`, feature mutation, MCP changes, and plugin changes are user-level
operations and are not part of project verification.

## 9. Verification workflow and warning boundary

`verify-project/scripts/verify.sh` is the single offline entry point. It creates a
temporary log directory, then runs:

1. Git status and `git diff --check`;
2. all `.codex` Python policy tests with bytecode writes disabled;
3. focused `RepositoryPolicyTests` on the iPhone Air simulator;
4. only if those policy gates pass, the canonical build;
5. the complete canonical unit and UI test suite;
6. exact warning classification.

The focused Swift test verifies that exactly one fixture-service launch argument is
inside the scheme's `TestAction` and enabled. If any infrastructure or focused policy
test fails, the script exits before the complete suite, preventing a broken fixture
boundary from progressing to a potentially live service selection.

Both simulator destinations use `iPhone Air` by default. Setting `VERIFY_DEVICE` overrides
only the simulator name, not the project, scheme, or action; the build remains generic.
CI sets it to `iPhone 16` on the `macos-15` runner because that image's default Xcode
16.4 toolchain has no iPhone Air simulator.
The script resolves that name once to the UDID of the simulator on the newest available
iOS runtime, because a runner image can hold several simulators with the same name and a
name-only destination makes `xcodebuild` warn about the ambiguity, which the warning gate
rejects.
It also pins `arch` to the host architecture from `uname -m`, because Xcode offers every
simulator twice on Apple silicon runners, as `arm64` and as `x86_64` under Rosetta, and
the same UDID alone is still ambiguous.

The classifier accepts only the three external diagnostics maintained in
`03-Architecture.md`: App Intents metadata extraction skipped by the App Intents
processor, Xcode's `DebuggerVersionStore` diagnostic, and the simulator runtime's
`UIAccessibilityLoaderWebShared` message naming both WebCore and WebKit. Every other
warning candidate fails verification. The debugger exception also recognizes Xcode's
paired, exact `IDELaunchParametersSnapshot: no debugger version` line, but not that
generic phrase from another emitter. Logs remain in the printed temporary directory.

Run the full workflow from anywhere in the checkout:

```bash
./.agents/skills/verify-project/scripts/verify.sh
```

## 10. Integration validation commands

The maintenance validation set is:

```bash
/usr/bin/python3 -B -m unittest discover -s .codex/tests -p 'test_*.py'
/bin/bash -n .agents/skills/verify-project/scripts/verify.sh
codex app-server --strict-config --listen stdio:// </dev/null
git diff --check
```

The first command includes hook tests, project-rule decisions, skill structure, script
syntax, and warning-classifier regressions. Run the full `verify-project` command when a
complete Xcode handoff is required.

## 11. Security limitations and rollback

Repository trust permits checked-in instructions and command hooks to affect Codex.
Review every change to `.codex/`, `.agents/skills/`, and `AGENTS.md` before renewing
trust. Do not store secrets in project TOML, hook payloads, logs, fixtures, skills, or
agent prompts. MCP credentials and plugin state remain user-level. Rule and hook results
do not make broad filesystem commands safe outside the exact cases tested, do not cover
hosted tools, and do not replace sandbox or approval controls.

To stop using the infrastructure without changing Git history:

1. End active Codex sessions.
2. Mark this exact checkout `untrusted` in user configuration.
3. Disable the project command hooks through `/hooks` if the client retains their trust
   records.
4. Repository skills have separate discovery under `.agents/skills`; untrusting project
   `.codex` configuration is not a skill-disable mechanism. Add user-level
   `[[skills.config]]` entries with each exact `SKILL.md` path and `enabled = false` if
   the skills must also be disabled, then restart Codex.
5. Reopen the repository and confirm the intended config, hook, rule, agent, and skill
   state before running further tools.

To roll back checked-in infrastructure, first preserve unrelated work and inspect
`git status` and `git diff`. The user can then revert the specific infrastructure commit
with `git revert <commit>` and review the resulting patch. Avoid deleting `.codex` or
`.agents` wholesale: those paths contain policy and workflow contracts, and an
unreviewed destructive restore can also discard later maintenance. After rollback,
re-run strict configuration and repository tests and review the user trust entries.

## 12. Deliberate omissions and GitHub Actions

No MCP server was added because verification requires only local Git, Python, Xcode,
and Codex CLI behavior; there is no repository service boundary or credentialed tool to
expose. No plugin was added because the workflows are project-specific checked-in
skills and agents, not a distributable user installation. The repository has a public
README and MIT license for manual GitHub publication.

The [CI workflow](../.github/workflows/ci.yml) runs on pushes to `main`, pull requests,
and manual dispatch. Its single `Gate` job uses read-only repository permissions, pins
its actions to commit SHAs, runs the Codex policy tests and the same offline
`verify.sh`, and uploads the verification logs whether the run passes or fails. A manual
run can select `macos-latest` or `macos-15`; the workflow uses `VERIFY_DEVICE=iPhone 16`
for the latter's default Xcode 16.4 simulator set. CI does not configure API access or
make live requests, publish releases, or replace the local verification contract.

No `Stop` hook was added because complete Xcode verification is costly and explicitly
invoked. Running it automatically at every turn boundary would add latency, can repeat
after feedback, and would still not replace the required Git handoff. Immediate command
safety belongs in `PreToolUse`; immediate patch whitespace feedback belongs in
`PostToolUse`; complete verification belongs in `$verify-project`.

The workflow treats `verify.sh`'s exit status as the gate and archives the log directory
printed by that script. It does not weaken the offline test environment or add runner
provisioning or publication configuration beyond the workflow itself.

The workflow's actions are pinned to commit SHAs. Dependabot checks the
`github-actions` ecosystem weekly; there are no Swift package dependencies to update.
`SECURITY.md` directs vulnerability reports through GitHub's private reporting flow.
The pull request template records what an agent did, what a person verified, and the
evidence for the change.

The workflow deliberately does not install the Codex CLI. `ProjectRuleTests` invokes
the real `codex execpolicy` checker, so that class skips itself when `codex` is not on
`PATH`. The hook, skill, and warning-classification tests still run in CI. A developer's
local `verify.sh` exercises the execpolicy tests wherever the Codex CLI is installed.
