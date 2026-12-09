## Why

Owner, 2026-12-09 (translated), on the review of RESHER 231 task 1.1: "Can review cover things like this? Will they be covered?" and then "Take all the proposals."

An opus reviewer judged the sonnet diff of RESHER 231/1.1 with the `lagrange-reviewer` skill:
- It caught the departure from design decision D1 (`tenant_id` left out of `@enforce_keys`), but only because the coder named the departure in its hand-back. Nothing in the skill asks the reviewer to hold the diff against the design's decisions.
- It saw that `for_register/2` accepted a `nil` company, and rated it non-blocking. A tenant field that can be `nil` is a tenant isolation risk.
- The loop reviewer's prompt does not even name `design.md` among what was approved (`packages/lagrange_loop/lib/lagrange/loop/finish.ex:41`).

`check-access-in-every-review-and-task-record` adds an access checklist to both reviewers. It covers policies, references, optional arguments, bypasses and cited SCRs, but neither design decisions nor `nil` tenants.

## What Changes

- **`coding-loop/FR-2178`: a review holds the diff against the design and refuses a `nil` tenant.**
  - The loop reviewer's prompt names `design.md` among what was approved.
  - It lists each design decision the diff's tasks cite (`D<n>`) as a checklist subject, answered `met` with a file and line, `scr` naming an accepted SCR, or `departed`. A `departed` answer, or a cited decision left unanswered, is a blocking finding.
  - It lists each struct field, attribute or argument the diff adds or changes whose name is in `openspec: [tenant_fields:]` (default `["tenant_id"]`) as a subject, answered with a test that refuses `nil`. A `missing` answer is a blocking finding.
  - The `lagrange-reviewer` skill asks the same two items in a lane review. The skill text lands with this change's first commit, because the orchestrator's lane reviews read it today.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2178` (added).

## Non-Goals

- Checking decisions by machine. A decision is prose; the reviewer judges it, and the runner only checks that each cited decision got an answer.
- Changing who decides tenant isolation. A departure that touches it stays an escalation item for the person.

## Metric

- `review_missed_design_departures`: departures from a cited design decision found after a change landed, per 21 days on RESHER's main.
  - Baseline: 1 on 2026-12-09 (231/1.1, caught only through the hand-back).
  - Target: 0 over the 21 days after the runner carries the checklist.
  - Guard: review send-backs per change rise by at most 20%.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/finish.ex`: the prompt and the verdict handling.
- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-reviewer/SKILL.md`: two items in section 2.
- Depends on `route-each-task-by-its-tier`: `verification/FR-9145` adds `openspec: [tenant_fields:]`.
- Products: none has to change. A product names further tenant fields under `openspec: [tenant_fields:]`.
