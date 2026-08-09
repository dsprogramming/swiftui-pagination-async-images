---
name: review-change
description: Perform a read-only, evidence-based review of a requested Git baseline or branch range by coordinating the repository's Swift concurrency, test isolation, and documentation reviewers. Use only when the user explicitly requests this potentially costly parallel review workflow.
---

# Review a change

1. Read the repository-root `AGENTS.md`, `docs/README.md`, the requested Git range, and
   the maintained documents relevant to the changed files. Resolve the exact baseline
   or branch range from the request; ask the user if it is materially ambiguous.
2. Keep the entire review read-only. Never edit files, apply fixes, stage changes,
   create commits, or use external integrations.
3. Inspect the range and changed-file list before delegation. Give every reviewer the
   exact range and only the task-local context needed for its independent scope.
4. Spawn all three configured custom agents:
   - `swift_concurrency_reviewer`: review changed production Swift and related
     architecture for concurrency, isolation, cancellation, ownership, dependency, and
     Swift 6 risks.
   - `test_isolation_reviewer`: review changed tests, test seams, scheme configuration,
     and affected production behavior for deterministic coverage and offline isolation.
   - `documentation_reviewer`: review maintained contracts, completion claims,
     localization, scope boundaries, and documentation affected by the range.
5. Require each reviewer to stay read-only, report only material behavioral findings,
   cite file paths and line references, explain the failure mode, and state its reviewed
   scope explicitly when it finds nothing.
6. Wait for all three reviewers. Do not publish a partial review because one finishes
   early or reports no findings.
7. Verify the returned evidence against the range. Remove duplicates, discard unsupported
   or style-only claims, and prioritize remaining findings by behavioral risk.
8. Report findings first, highest severity first, with concise evidence and actionable
   reasoning. Then identify the reviewed range and specialist scopes. If nothing material
   remains, say `No findings.` explicitly and summarize the evidence reviewed.
