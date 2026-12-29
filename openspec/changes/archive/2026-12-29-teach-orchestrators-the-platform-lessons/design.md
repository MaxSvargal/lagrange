## Context

One orchestrator kept 63 memory notes over about four weeks, most written
as the owner's corrections with a Why and a How to apply. Each new session
of that orchestrator read them; no other orchestrator could.

## Evidence

The triage (the lane report holds the full table, one line per note):

- 14 notes were already enforced by code or specs, for example the queued
  lane gate (`deployment/FR-533`), citation resolution (`verification/FR-1018`),
  the idle host first in the cycle (`coding-loop/FR-435`), and one train in
  flight (`coding-loop/FR-848`).
- 20 were host, owner or product facts, or stale.
- 4 are rules for code (`enforce-orchestrator-lessons-in-the-loop`).
- 25 notes and one later owner order merged into the 23 lessons of
  `references/lessons.md`. The
  costliest failures behind them: landed speed-ups undeployed for days
  while knobs were tuned on symptoms; 315 gate commands stopped at their
  background limit in two days; hand retries made 231 of 267 check host
  runs refusals; a script pushed and queued a red tree past a failed
  check; self-matching waiters idled gates for 70 minutes; an unquoted
  heredoc ran a brief's commands on the wrong machine; a stale upstream
  turned two trains red; lanes stopped to make room lost their work.
- The installed copy of the skill led the source on four sections and
  lagged it on five; `mix gatehouse.openspec.skills --check` reports such
  drift in a product (`coding-loop/FR-130`).

## Decisions

- D1. Lessons go into a reference, not SKILL.md: SKILL.md is at its line
  cap (`packages/gatehouse_openspec/test/claude_plugin_test.exs:182`), and
  only the delivery check and the found-defect rule change the cycle.
- D2. The decision log is the loop's ledger (`coding-loop/FR-196`) in loop
  mode; a file outside the repository only in lane mode. Plan items point
  to `coding-loop/FR-876`, grants to `coding-loop/FR-904`, so the
  references retire their bridges when those land.
- D3. A process lesson enters only through a change that edits
  `lessons.md`; gate failures keep their own automatic path
  (`mix lagrange.lessons`). A rule code can hold becomes a code draft.

## Risks / Trade-offs

- Lessons age. The "Keep learning" section says to drop a lesson when its
  rule lands in code.
