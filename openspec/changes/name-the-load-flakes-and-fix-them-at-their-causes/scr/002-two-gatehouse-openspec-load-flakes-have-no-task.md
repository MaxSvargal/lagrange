# SCR-002: two gatehouse_openspec load flakes have no task in this change

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

## Trigger

Signature: repeat-gap
Criterion: tasks.md section 3 (gatehouse flakes)
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> Section 3 of `tasks.md` names one `gatehouse_openspec` flake, H9 (task
> 3.6). No task names
> `packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs`
> or `packages/gatehouse_openspec/test/gatehouse/open_spec/renumber_test.exs`.

## Why the loop cannot satisfy it

Task 3.6's verification runs two copies of the whole `gatehouse_openspec`
suite side by side under `mix gatehouse.flake`. On 2026-11-06, with the
3.6 fix in the tree, the first run of each copy failed, and neither failure
was a `:tmp_dir` collision (no `File.Error` in either log):

- `Gatehouse.OpenSpec.ClaudePlugin.BackgroundGateTest`
  "testing/FR-1033/S1 a commit returns at once and its verdict lands later"
  failed `assert elapsed < 5_000` with "the commit took 6374 ms" (seed
  369457).
- `Gatehouse.OpenSpec.RenumberTest` "an id inside a longer id or capability
  is left alone" failed with `ExUnit.TimeoutError` after 60000 ms (seed
  165940).

MEASURED 2026-11-06, 14 schedulers, 1-minute load average 162 to 272 (other
lanes shared the machine): one run of each copy, two failures, no
collision.

Hypotheses, not yet confirmed by an injection:

- H11: FR-1033/S1 bounds the commit's wall time by a clock (5 s), while the
  behaviour it guards is that the commit does not wait for the gate. Under
  load the commit's own git work passes 5 s. The test's stub gate sleeps
  30 s, so the state to assert is that the commit returned before the stub
  finished, not a fixed bound. Injection to try: a 6 s pause in the
  commit hook before it hands the gate off.
- H12: `Handback.run/2` over the fixture lane runs git subprocesses whose
  total passes ExUnit's 60 s default under load, as H5 does for a gate.
  Injection to try: a 20 s pause in the fixture's `git` path.

Neither can be fixed and verified 20 of 20 inside this lane's session, and
neither is H9, so 3.6's own verification counts collisions only.

## Fault layer

Plan

The change's task list lacks these two flakes.

## Proposed replacement

> - [ ] 3.10 `packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs` `testing/FR-1033/S1`, hypothesis H11 (a 5 s wall-clock bound on the commit, where the guarded state is that the commit returns before the gate ends). Injection to try: a 6 s pause in the commit hook before the hand-off. The fix asserts on the stub gate's state at the commit's return. Verify as above.
> - [ ] 3.11 `packages/gatehouse_openspec/test/gatehouse/open_spec/renumber_test.exs` "an id inside a longer id or capability is left alone", hypothesis H12 (`Handback.run/2` over a fixture lane against the 60 s timeout). Injection to try: a 20 s pause in the fixture's `git` path. Verify as above.

## Behavior change?

**NO**

Both fixes would touch tests only.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/testing/spec.md
- [x] tasks.md (add 3.10 and 3.11 as above)
- [ ] tests for <criterion ids>

## Alternatives considered

- Count these failures against 3.6: rejected, because 3.6's hypothesis is
  the shared `:tmp_dir` path and neither failure touched one.
- Quarantine both now by D4: left to the tasks above, which own the
  evidence.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept as recommended with 3.10 narrowed; the 5 s bound of FR-1033/S1 is already gone (judge-tests-by-work-not-host-speed design D5, commit 4cce229a47), so 3.10 only verifies it, and 3.11 records H12 for renumber_test.exs, still on Handback.run/2 with no task.
