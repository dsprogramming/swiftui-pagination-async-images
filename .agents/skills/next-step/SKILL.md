---
name: next-step
description: Implement exactly the first unchecked step from the project development plan, verify it, update progress, and stop.
---

# Implement the next development-plan step

Follow this workflow in order:

1. Read the repository-root `AGENTS.md` completely and obey it.
2. Follow its documentation routing. Read `docs/README.md`, then open
   `docs/07-Development-Plan.md`, and read every maintained document routed by the
   selected step before implementing anything.
3. Find the lowest-numbered `## Step N` section with unchecked implementation items.
   Ignore the reusable Definition of Done checklist when identifying the step. If no
   development step is unchecked, report that the plan is complete and stop.
4. Implement only the selected step. Include its production code, tests, fixtures, and
   required documentation changes, and follow every test-first instruction. Do not begin
   or partially implement a later step, even when it appears trivial.
5. Apply all architecture rules, dependency boundaries, concurrency requirements,
   engineering standards, testing requirements, documentation requirements, and the
   complete Definition of Done defined by the maintained documentation.
6. If the documentation does not cover a required decision, stop and ask the user with
   concrete options. After the user decides, record the decision as an ADR before
   implementing it. Record every accepted deliberate simplification in the technical-debt
   registry.
7. Run the step-specific tests and the exact canonical build and test commands from
   `AGENTS.md`. If verification fails, keep the selected step unchecked and continue
   working only within that step until verification passes or a genuine blocker requires
   user input.
8. Only after the canonical build and tests pass, mark every completed item in the selected
   step and update any related maintained documentation required by that step. Leave all
   later steps and the reusable Definition of Done checklist unchanged.
9. Do not stage files or create a Git commit unless the user explicitly requests it.
10. Stop after the selected step. Report the implementation, tests, verification results,
    documentation and checkbox updates, and any blocker or deliberate limitation.
11. End with exact copy-paste-ready Git handoff commands. Use `git add -- ...` with only
    the files changed by the selected step; never use `git add .` or `git add -A`. Provide
    `git commit -m "step-NN: ..."` with a message that explains why the change exists.

Never advance a second development-plan step during the same invocation.
