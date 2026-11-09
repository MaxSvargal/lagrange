## ADDED Requirements

### Requirement: `coding-loop/FR-248` - an ask the picker now skips is withdrawn

The loop SHALL withdraw a waiting run whose task is open and the task
picker of `coding-loop/FR-235` now skips, at each watch tick and on
`mix lagrange.loop status` and `mix lagrange.loop inbox`. A withdrawn run
SHALL end with the ask `withdrawn: REASON`, REASON being the picker's skip
reason, SHALL leave the inbox, and SHALL be recorded as a `skipped` event
with that reason, so `status` lists it under "Skipped:". `inbox` SHALL
print one `withdrawn` line with the reason for each run it withdraws. A
waiting run whose task the picker would run SHALL stay waiting. The task
stays open in `tasks.md`, and the next loop of its change SHALL pick it
once the reason clears.

#### Scenario: an ask on an attended task is withdrawn {#coding-loop/FR-248/S1}
- **GIVEN** change `c` with tasks 1.1 `(attended, {person: machine})` and 1.2 plain, and a waiting run with an ask for each
- **WHEN** the waiting runs are checked
- **THEN** run 1.1 ends with the ask `withdrawn: attended: ...`, run 1.2 stays waiting, the inbox lists only 1.2's ask, `status` lists `c 1.1: attended` under "Skipped:", and a second check withdraws nothing

#### Scenario: an ask waiting on an unlanded change is withdrawn and picked again {#coding-loop/FR-248/S2}
- **GIVEN** task 1.1 "After `x` lands, ..." with a waiting run, and `openspec/changes/x` exists
- **WHEN** the waiting runs are checked, and later `x` is archived
- **THEN** the run ends with the ask `withdrawn: waits for x to land ...` and leaves the inbox, and after the archive the picker picks 1.1

#### Scenario: the watch's tick withdraws {#coding-loop/FR-248/S3}
- **GIVEN** an attended task with a waiting run
- **WHEN** the watch reads the base
- **THEN** the run ends withdrawn and the inbox lists no ask
