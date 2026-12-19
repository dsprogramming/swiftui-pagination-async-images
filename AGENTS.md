# Pagination & Async Images

An iOS app built with SwiftUI, with a minimum deployment target of iOS 18.0 and Swift 6.0.
The skeleton was generated from `docs/spec.md`.

## Working language

**English only.**
This applies to documentation, code, code comments and docstrings, commit messages, test names and test descriptions, and replies in chat.

The skeleton was originally generated in Ukrainian; it has been translated.
Nothing new is written in any other language. If non-English text is found anywhere in the repository, translating it is part of the current step, not a separate task.

## Data

Everything the agent reads goes to the model provider, so the data boundary is what the
agent is allowed to read.

- Forbidden: secrets, keys, tokens, personal data of citizens, production data,
  database dumps, and logs with personal data.
- Test data is synthetic and lives in the repository; no live API supplies test data.
- A project with sensitive data uses only a plan or contract that does not store the
  data and does not train on it, and records that decision in the project's maintained
  decision record.
- Secret-bearing paths (`.env`, `*.pem`, `*.key`, `*.p8`, `*.p12`, `~/.ssh`, `~/.aws`)
  are outside the agent's input; do not open or display them. This checkout has no
  separate deny layer for secret paths, so that instruction and human review are the
  current boundary.
- If you find a secret, stop and tell the user; treat the secret as compromised and
  rotated.

## Sandbox

The expected Codex mode is `sandbox_mode = "workspace-write"` with network access
disabled. The repository's checks are intentionally offline, and the repository cannot
set a developer's sandbox policy itself.

If the active session is not `workspace-write`, or has network access enabled, stop and
ask the user to restart it in the expected sandbox; do not continue with wider
permissions. Read-only reviewer subagents may continue in their narrower declared
sandbox.

## Subagent policy

Subagents may be used for independent read-heavy audits, exploration, testing analysis,
and documentation review. The primary agent owns synthesis and every edit; parallel
write-heavy work is prohibited. The primary agent must wait for every requested
reviewer, use no more than three child agents, and keep ordinary small maintenance or
implementation work single-agent.

## Documentation routing

All project documentation lives in `docs/`.

1. Start with `docs/README.md`; it is the documentation index and summarizes the current state.
2. For implementation work, open `docs/07-Development-Plan.md`; it is the single source of truth for progress between sessions.
3. Read the documents linked by the selected development step before implementing it. In particular:
   - `docs/01-Specification.md` defines the quality bar and behavior rules.
   - `docs/02-API-Contract.md` defines the remote-service boundary.
   - `docs/03-Architecture.md` defines layers, dependencies, concurrency, engineering standards, and ADRs.
   - `docs/04-Pagination.md`, `docs/05-Image-Loading.md`, and `docs/06-Testing.md` define the detailed behavior and required test cases.
4. Treat `docs/spec.md` as historical input only; it is not maintained and is superseded where the maintained documentation says otherwise.
5. For Codex configuration, trust, hooks, rules, custom agents, project skills, and
   verification infrastructure, read `docs/08-Codex-CLI-Infrastructure.md`.

If a decision is needed that the documentation does not cover, stop and ask the user, offering concrete options. Do not invent architecture silently. After the user decides, record the decision as an ADR in `docs/03-Architecture.md` before implementing it.

## Command workflow: Implement the next development-plan step

When the user gives the command **“Implement the next development-plan step.”**, follow this workflow exactly:

1. Read this file, `docs/README.md`, and `docs/07-Development-Plan.md`, then read every maintained document routed by the next step.
2. In `docs/07-Development-Plan.md`, find the lowest-numbered `## Step N` section that still has unchecked implementation items. Do not mistake the reusable Definition of Done checklist for a development step.
3. Implement only that one development step. Do not begin or partially implement any later step, even when it appears trivial.
4. Keep the step's production code, tests, fixtures, and required documentation changes in the same step. Follow every test-first instruction in the plan and testing documentation.
5. Apply the complete Definition of Done in `docs/07-Development-Plan.md`, including architecture, technical-debt, localization, documentation, warning, and code-quality requirements.
6. Run the canonical build and test commands below. If either fails, keep the step unchecked and continue working only within that step until verification succeeds or a genuine blocker requires user input.
7. Only after the build and tests succeed, update the selected step's checkboxes and any related maintained documentation required by that step. Do not change checkboxes for later steps.
8. Prepare the Git handoff defined below, using a `step-NN:` commit message that explains why rather than restating the diff. Do not stage or commit unless the user explicitly asks.
9. Stop after that single step and report what changed, the verification results, the documentation/checkbox updates, and the Git handoff.

This workflow does not run for repository maintenance, documentation-only administration, configuration work, or migration work unless the user explicitly asks to implement a development-plan step. Such work must not advance or check off a product-development step.

## Codex infrastructure maintenance

- Keep repository configuration local and credential-free. Do not add an MCP server,
  plugin, automation, publication file, or lifecycle hook without an explicitly scoped
  request and maintained documentation for its actual behavior.
- Treat custom reviewers as read-only. The primary agent owns synthesis, independent
  validation, and every repair.
- Validate infrastructure changes with the hook/rule/skill tests, strict configuration
  parsing, Bash syntax checks, and `git diff --check` documented in
  `docs/08-Codex-CLI-Infrastructure.md`.
- Run `$verify-project` when a complete offline Xcode handoff is required. A failed
  fixture-policy gate must stop before the complete test suite.
- Infrastructure maintenance does not update product-step checkboxes or technical-debt
  status unless the corresponding maintained state actually changes.

## Git handoff

- Do not stage as part of an implementation task. Return the exact handoff commands
  instead. Staging requires a separate, later user request.
- Never run `git commit` or request approval to run it, even when the user asks for a
  commit. Print the complete copy-paste-ready `git commit -m "..."` command on one line
  instead.
- After every task that changes repository files, include exact copy-paste-ready Git commands in the final response.
- Include an exact `git add -- ...` command that lists only the files changed by the current task, including deleted and newly created files.
- Format every `git add` handoff as a multiline command: put `git add -- \` on the first line, indent each file path by four spaces on its own line, and end every path line except the last with `\`.
- Do not use `git add .` or `git add -A` when unrelated working-tree changes may exist.
- Include an exact `git commit -m "..."` command with a suitable commit message.
- For development-plan steps, follow the documented `step-NN:` commit-message policy.
- For migration or repository-maintenance work, use an appropriate Conventional Commit prefix such as `chore:`, `docs:`, `test:`, `refactor:`, or `fix:`.
- Do not execute the add command unless the user explicitly requests it. Never execute
  the commit command.
- If the task produced no repository changes, explicitly state that no commit is required.

## Canonical commands

Build:

```bash
xcodebuild -project PaginationAndAsyncImages.xcodeproj -scheme PaginationAndAsyncImages -destination 'generic/platform=iOS Simulator' build
```

Tests:

```bash
xcodebuild -project PaginationAndAsyncImages.xcodeproj -scheme PaginationAndAsyncImages -destination 'platform=iOS Simulator,name=iPhone Air' test
```

Do not report a development step as ready until both commands pass and the complete Definition of Done is satisfied.

## Project working rules

- The app and test targets use file-system synchronized groups. Add new source files directly under `PaginationAndAsyncImages/`, `PaginationAndAsyncImagesTests/`, or `PaginationAndAsyncImagesUITests/` as appropriate. Do not edit `project.pbxproj` merely to add synchronized files.
- There is no `Info.plist` source file; Xcode generates it. Add new keys as `INFOPLIST_KEY_*` entries in the target's build settings.
- Unit tests use Swift Testing (`import Testing`, `@Test`, `#expect`). UI tests use XCTest.
- Tests never use the real API. Use the fake service and stubbed `URLProtocol` seams defined in `docs/06-Testing.md`.
- Respect the dependency rules in `docs/03-Architecture.md` literally. With one target, review and tests are the enforcement mechanism.
- Keep one primary type per file, with the file name matching the type name.
- Every user-facing string belongs in `Localizable.xcstrings`, never as a displayed literal in Swift source.
- Do not add third-party networking or image libraries, and do not replace the custom image-loading exercise with a system component that hides it.
