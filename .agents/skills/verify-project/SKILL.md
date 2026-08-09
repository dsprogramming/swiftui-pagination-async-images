---
name: verify-project
description: Run this repository's complete offline verification workflow, including Git checks, Codex hook-policy tests, project policy tests, the canonical build, the full unit and UI test suite, and warning classification. Use after repository changes or before a Git handoff when complete project verification is requested.
---

# Verify the project

1. Read the repository-root `AGENTS.md`, `docs/README.md`, the warning policy in
   `docs/03-Architecture.md`, and the network policy in `docs/06-Testing.md`.
2. Keep the workflow read-only with respect to the repository. Never edit, stage,
   commit, delete, install dependencies, or contact the real API.
3. Run `scripts/verify.sh` from any path inside the repository. Do not replace its
   iPhone Air destination or weaken its command set unless maintained documentation is
   changed through a separate decision. The script must stop before the canonical build
   and complete test suite when a Codex or focused fixture-policy gate fails.
4. Preserve and report the log-directory path printed by the script. Do not summarize
   away command failures.
5. Report each check's result, the complete unit/UI test totals, and both warning
   classes. Treat Swift, Clang, app-source, and concurrency warnings as failures. Accept
   only the three external Xcode/runtime diagnostics named by the maintained warning
   policy.
6. Confirm that the focused policy test enforcing fixture services passed. If any
   evidence suggests a live service or real network was used, report verification as
   failed.
