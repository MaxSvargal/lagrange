# SCR-001: task 3.1 measures the key on `mix gatehouse.run prepush` over two land trees

Status: accepted

Recommended: accept; replace task 3.1's text with the one below.

## Trigger

Signature: unmeasurable task
Criterion: task 3.1, design "Risks / Trade-offs" (hash time against run time)
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

Task 3.1: "Run `mix precommit` twice in two fresh lanes made with `mix
gatehouse.lane.new` from the same commit, and record under this task each
keyed step's hash time, its median run time and the second lane's wall time
against the first."

## Why the loop cannot satisfy it

Design D3 puts the key in `Gatehouse.Gates.run_with_ledger/3`, which runs
every gate but `precommit`. `mix precommit` calls `Gatehouse.Gates.run/2`
with the diff scope and reads no key, so two precommit runs measure nothing
of this change. A second fresh lane on the same tree also stops at the
shared precommit verdict (`testing/FR-1113`) before any step runs. The
figures task 3.1 asks for exist only on a gate that reads keys.

## Fault layer

Tasks

## Proposed replacement

- [ ] 3.1 Run `mix gatehouse.run prepush` on two land trees made from the same `main` commit, the second after a merge that changes no file a keyed step's `paths:` match, and record under this task each keyed step's hash time, its median run time and the second tree's wall time against the first, with `MEASURED <date>` and a row in `docs/agents/measurements.md`. Remove the key from any step whose hash takes more than half its median run. {no-behavior: measurement; the tests of 1.1 cover the logic}

## Behavior change?

**NO**

The key and its lookup are unchanged; only where the measurement runs moves.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml (none)
- [ ] specs/testing/spec.md (none)
- [x] tasks.md task 3.1

## Alternatives considered

- Keep 3.1 on `mix precommit` and record a null result: rejected, it would
  not test the risk the design names (hash time against run time).
- Make `mix precommit` read keys: rejected, it widens D3 and the scope of
  this change.

## Decision

By: orchestrator (standing permission 13)
Date: 2026-11-16
Rationale: Accepted as proposed. Only a gate that reads keys can measure the hash against the run time.
