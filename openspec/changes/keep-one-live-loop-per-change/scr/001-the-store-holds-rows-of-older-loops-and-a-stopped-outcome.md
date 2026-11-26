# SCR-001: coding-loop/FR-294 lists outcomes main has widened, and its migration blinds the other loop

Status: accepted
Covers: openspec/changes/keep-one-live-loop-per-change/tasks.md#1.1

Recommended: accept; `stopped` is a terminal state, and a row with no outcome reads as `running` without a migration that writes `running`.

<!-- Written by the agent that detected the problem (lane livefix-1125, task 1.1). -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-294`
Iterations affected: 1 (lane/livefix-1125, task 1.1)
Cost to date on this criterion: $0.00

## Current text

> A loop SHALL be in exactly one of `running`, `waiting`, `converged`,
> `stalled`, `refused` and `failed`, and SHALL start in `running`.

> A loop stored with no outcome SHALL read as `running`.

## Why the loop cannot satisfy it

1. `coding-loop/FR-397` (landed) says a loop's outcome SHALL be one of
   `converged`, `waiting`, `stalled`, `refused`, `failed` or `stopped`, and
   `mix lagrange.loop stop` finishes a loop `stopped`. The list above and the
   contract's `one_of` leave `stopped` out, so building them breaks FR-397.
2. Design D5 sets every null outcome to `running` and the column to NOT NULL
   DEFAULT `running`. One database serves two loops on two code versions.
   MEASURED 2026-11-25 on `lagrange_loop_dev1`: rows of `/home/dev1/loops/lagrange`
   and `/home/dev1/loops/resher`, and live sessions `watch:lagrange` and
   `watch:resher`. The RESHER pin (6c7f0bad2) reads a live loop as
   `is_nil(outcome)` (`packages/lagrange_loop/lib/lagrange/loop/store/loop.ex`
   line 41 at that commit). After the migration it sees no live loop, releases
   the claim of every change it runs and starts each of them again every tick:
   the duplicate this change removes.

## Fault layer

Spec

## Proposed replacement

> A loop SHALL be in exactly one of `running`, `waiting`, `converged`,
> `stalled`, `refused`, `failed` and `stopped`, and SHALL start in
> `running`. A row stored with no outcome SHALL read as `running`, and the
> store SHALL keep writing no outcome for a running loop while a loop on
> older code may share its database.

## Behavior change?

**YES**

`stopped` stays an outcome. No existing row changes, so a loop on older code
keeps reading its own live loops.

## Blast radius

coupled
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml (person): `outcome` `one_of` gains `:stopped`; `allow_nil?: true`, no default
- [ ] specs/coding-loop/spec.md (`coding-loop/FR-294`, its S2 without "when the store is migrated")
- [ ] design.md (D4 from a nil state, D5 step 1 removed)
- [ ] tasks.md (1.1)

## Alternatives considered

- Raise the RESHER pin first, then migrate. Workable, but every later
  product with an older pin meets the same fault.
- Scope the update to one repository's rows. Rejected: the column default
  still writes `running` into the other loop's rows.

## Accepted text

> A loop SHALL be in exactly one of `running`, `waiting`, `converged`,
> `stalled`, `refused`, `failed` and `stopped`, and SHALL start in
> `running`. A running loop SHALL be stored with no outcome, and a row
> stored with no outcome SHALL read as `running`, so that a loop on older
> code that shares the store still reads it as live.

## Decision

By: person
Date: 2026-11-25
Rationale: accepted with an amended text, recommended by lane scrdec-1125. The clause "while a loop on older code may share its database" names a condition no code can test; the accepted text stores a running loop with no outcome and reads no outcome as `running`, so a loop on older code still reads it as live (spec `coding-loop/FR-294`). AshStateMachine refuses a nil-able state attribute (its AddState transformer), so design D4 replaces it by a move table. The contract row is as proposed.
