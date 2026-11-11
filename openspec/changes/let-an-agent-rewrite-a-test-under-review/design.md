## Context

`verification/FR-1002` refuses an agent's diff that loses assertions or
rewrites a test with no `lib/` change. The rule is right for the common
case (an agent making a red test green by weakening it) and wrong for
the rare one (a rewrite that is the fix). The owner's rule of
2026-11-05 keeps people on the specs, so "a person commits it" is not an
answer. The hand-back of `hand-back-a-lane-after-a-trial-merge` already
keeps one verdict record per tree hash (`testing/FR-1033`), read by the
hand-back and the land step; it is the natural place for an item that
must be closed before landing.

Since task 6.1 of `stabilize-the-loop-and-main-gate`, an assertion line
moved unchanged to another test file counts on neither side of
`verification/FR-1002`, so a trailer covers only a rewrite that changes or
drops assertions.

## Decisions

- **D1. Declare, then review; never self-approve.** The agent declares a
  rewrite in a `Test-Rewrite: PATH - REASON` trailer, one per file. The
  rule then reports (`warned`) instead of refusing, and records an open
  item. The agent cannot close it: `mix gatehouse.rewrite decide`
  refuses `GATEHOUSE_ACTOR=agent`. The loop's reviewer session closes it
  through the runner (`runner` actor), a lane's orchestrator or a person
  closes it directly. Alternative: a person commits every rewrite
  (rejected: the owner's rule, and it stalled lanes on 2026-11-05).
  Alternative: allow a rewrite when the task's `Caught-by:` test still
  fails under its `Fault-injection:` (rejected for now: only tasks with a
  recorded fault have one, and a mutation run per commit is the cost the
  hand-back moved off the commit path; the reviewer may use it as
  evidence).
- **D2. A trailer that declares nothing is refused.** A trailer whose
  path the diff does not change, or whose reason is empty, is a finding
  that blocks, so a blanket trailer cannot open every file.
- **D3. `keep` needs evidence; `restore` keeps the item open.** `keep`
  takes `--evidence` (a scenario id, a test, or a fault the rewritten
  test still catches). `restore` records the reason and leaves the item
  open until a later commit's diff against the base no longer loses the
  assertions, at which point the item closes by itself.
- **D4. Lagrange's read-only list is the one lane briefs already state.**
  `readonly:` lists `.gatehouse.exs`, `.githooks/**`,
  `packages/gatehouse_openspec/priv/openspec/principles.md`,
  `openspec/specs/**`, `openspec/config.yaml` and
  `openspec/changes/*/contract.yaml`. `proposed/contract.yaml` stays
  writable (`verification/FR-1033`). The approve command still moves a
  proposed contract into `contract.yaml`: its actor is a person, the
  orchestrator or the runner, never `agent`, and the step refuses only
  `agent`. The entry for `.gatehouse.exs` is the one
  `keep-repository-text-in-english` task 4.2 asks for; whichever lands
  first adds it and the other's task is then already true.
- **D5. Tick evidence only where there is behaviour.** `tick_requires:`
  is `["Fault-injection:", "Caught-by:"]`, applied only to a task whose
  text names a scenario id (`capability/FR-N/Sn`). A gate-run task or a
  text task names none and ticks bare. Alternative: every task
  (rejected: a gate run has no fault to inject, and the rule would be
  satisfied with filler lines).
- **D6. The settings edit is the person's.** `.gatehouse.exs` is the
  person's file; task 2.2 is marked `{person: ...}` and quotes the exact
  lines, so the person pastes and commits them.

## Risks / Trade-offs

- **A reviewer that keeps every rewrite.** The verdict needs evidence,
  and the hand-back prints each item with its counts, so a careless
  `keep` is visible in the lane's report. Counting `keep` against
  `restore` over time is left to the loop's metrics.
- **The trailer is read from the commit message, which the pre-commit
  hook does not see.** The rule runs where the message exists: the
  `commit-msg` hook, or the background gate of `testing/FR-1033` on the
  made commit. The plan pins the rule there (task 1.1).

## Open Questions

None. Each was decided above (D1 to D6) by the planner's best-practice
judgement and is open to the person through an ask on approval.
