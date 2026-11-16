# SCR-004: `mix precommit` reads and records step keys too

Status: accepted

Recommended: accept; add scenario `testing/FR-1186/S5`, its contract row and task 1.4 as below, and drop the precommit exclusion from design D3.

## Trigger

Signature: spec wider than the design
Criterion: `testing/FR-1186` ("A run in any worktree of the repository SHALL report the step as passed earlier") against design D3 and SCR-001
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

`testing/FR-1186` speaks of "a run in any worktree". Design D3 places the
lookup in `Gatehouse.Gates.run_with_ledger/3`, and SCR-001 records that
`mix precommit` calls `Gatehouse.Gates.run/2` and reads no key. The
orchestrator's brief of 2026-11-16 sets the goal as reuse "at precommit and
prepush".

## Why the loop cannot satisfy it

As built, a precommit neither reads nor records a key, so the requirement's
"any run" holds for every gate but the one that runs most often. A lane's
precommit scopes a `paths:` step by the diff against the base, not against
the last commit: once a lane touched `packages/*/priv/ansible/**`, every
later precommit of that lane reruns `ansible_lint` (median 36.1 s, MEASURED
2026-11-16 on the Mac seat, 105 prepush runs in `.git/gatehouse/ledger.tsv`)
on files that did not change since the last green precommit. A `paths:` step
runs whole under the diff scope (`Gatehouse.Planner.plan/3` gives
`{:run, []}`), so its pass at precommit is the same verdict a prepush
records, and a key recorded at precommit is safe for a prepush to reuse.

## Fault layer

Design

## Proposed replacement

Design D3, added paragraph: "`mix precommit` reads and records keys the same
way, after its tree verdict (`testing/FR-1113`) and its diff scope: a step
the diff leaves `:unaffected` is not looked up, and a step the diff reaches
is skipped on a recorded key. `mix precommit --all` reads none."

`testing/FR-1186`, new scenario:

```
#### Scenario: a precommit reuses a key {#testing/FR-1186/S5}
- **GIVEN** a lane whose diff against the base reaches a step with `paths: ["docs/**/*.md"]`, and a key recorded for the current `docs/` contents
- **WHEN** a commit changes only `lib/` and `mix precommit` runs
- **THEN** the step is reported as passed earlier on its inputs and its check does not run, and a precommit that runs it records its key
```

contract.yaml, new row: `testing/FR-1186/S5`, test
`test/gatehouse/step_key_test.exs`, app `gatehouse`.

tasks.md, new task:

- [ ] 1.4 Write `testing/FR-1186/S5` first in `packages/gatehouse/test/gatehouse/step_key_test.exs`; red while `gate_run(:precommit, ...)` calls `run/2` with no `passed:`. Then compute the keys in the precommit path, pass the key lookup as `passed:` and record each `:ok` or `:warned` result's key, with `--all` reading and recording none. Verify S5, S1 to S4 and `testing/FR-1113`'s tests. Oracle: a precommit that records but does not read fails S5's skip; one that reads under `--all` fails S4.

## Behavior change?

**YES**

A precommit skips a `paths:` step whose inputs passed before in any
worktree, and records the passes it runs.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] contract.yaml, one scenario row (a person's commit)
- [x] specs/testing/spec.md, scenario S5
- [x] design.md D3
- [x] tasks.md task 1.4

## Alternatives considered

- Read keys at precommit, never record: rejected, a lane's precommits would
  then hit only on keys a prepush wrote, which a lane rarely runs between
  its tasks.
- Keep precommit out (SCR-001's alternative): rejected by the brief's goal;
  SCR-001 moved the measurement, it did not weigh the precommit's wall time.

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: Accepted as proposed. The goal is reuse at precommit too, and a precommit runs a `paths:` step whole, so its pass is the verdict a prepush would record.
