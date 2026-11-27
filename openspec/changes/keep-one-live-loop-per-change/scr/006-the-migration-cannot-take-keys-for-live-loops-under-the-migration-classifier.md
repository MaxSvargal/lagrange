# SCR-006: coding-loop/FR-293 asks the migration for a data backfill that the migration classifier withholds

Status: accepted
Covers: openspec/changes/keep-one-live-loop-per-change/tasks.md#2.3

Recommended: accept option A; the migration only creates `loop_leases`, and the watch's tick takes the keys of live loops that hold none, newest first, right after its settle pass, so the classifier keeps admitting only additive statements.

<!-- Written by the agent that detected the problem (lane livefix4-1126, task 2.3). -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-293` (its last sentence, S4) and design D5 step 2, against the platform migration classifier
Iterations affected: 2 (lane/livefix3-1125 and lane/livefix4-1126, task 2.3, not built)
Cost to date on this criterion: $0.00

## Current text

`coding-loop/FR-293`:

> The migration SHALL take keys only for loops live by this rule, newest
> first.

design.md D5:

> 2. Insert one lease per (repo_root, change) of each loop live by
>    `coding-loop/FR-293` (no outcome, or `waiting` with a task run that
>    waits or runs), newest first, epoch 1, `ON CONFLICT DO NOTHING`; a
>    running loop's lease expires `stale_after` from the migration, a
>    waiting loop's has none.

## Why the loop cannot satisfy it

Taking keys "only for loops live by this rule" in a migration is an
`execute("INSERT INTO loop_leases ... SELECT ... FROM loops ...")`. The
`migrations.check` step classifies every raw statement with
`Lagrange.PlatformMigrationClassifier`, whose `sql_category/1`
(`packages/lagrange_kernel/lib/lagrange/platform_migration_classifier.ex:327`)
recognises only `CREATE [UNIQUE] INDEX` and `CREATE EXTENSION IF NOT EXISTS`
and reads everything else as `:unclassifiable`. The step withholds such a
migration. It already withheld this change's task 4.1 backfill
(`UPDATE loops SET finished_at = inserted_at`, first 178 gate of
lane/livefixrest-1125, "unclassifiable: execute(UPDATE ...)"), and task 4.1
was built without it.

The design also already has a pass that runs at every tick over the same
rows: the settle pass of D1 (`Lagrange.Loop.Store.LoopMove.settle/1`,
`packages/lagrange_loop/lib/lagrange/loop/store/loop_move.ex:112`) and the
orphan pass of D5 that stops a live loop holding no key. The backfill fits
between them, and a tick on a store with no live loop without a key does
nothing.

## Fault layer

Spec

## Proposed replacement

Option A (recommended): a data step at the watch's start, not in the
migration. `coding-loop/FR-293`'s last sentence becomes:

> The migration SHALL only add the key table. Each watch tick, after it
> settles waiting loops, SHALL take the keys of the loops live by this
> rule that hold none, newest first, and only then stop the live loops
> left without a key.

S4 keeps its text ("WHEN the store is migrated and the watch ticks"). Design
D5 step 2 moves into the tick: `LoopMove.adopt/1` takes one lease per change
of each live loop without one, newest first, through the `take` action (a
held change is skipped, not raised), epoch 1, a running loop's lease expiring
`stale_after` from the tick and a waiting loop's with none; the orphan pass
then stops each live loop still without a key by D5's four steps. Task 2.3's
text says "the key adoption in the tick" for "the lease backfill". The
migration classifier is unchanged.

Option B: a classified data migration category. `sql_category/1` gains a
`:data` category for `INSERT INTO <table> ... SELECT ... ON CONFLICT DO
NOTHING` into a table the same migration creates, with its own guard (one
statement, no `DELETE`, `UPDATE` or `DROP`, the target created earlier in
the file) and a kernel test of each refusal; `migrations.check` admits it.
FR-293 keeps its text.

## Behavior change?

**NO**

Both options leave every live loop holding its keys after the first tick,
newest first. Option A takes them one tick after the deploy, not in the
deploy; a loop started in between takes its own keys at its start, and the
older duplicate is stopped by the same tick, as D5 already says.

## Blast radius

local
Capabilities affected: coding-loop (option B also the platform migration
check of `lagrange_kernel`)

## Downstream regeneration required

- [ ] contract.yaml: unchanged
- [ ] specs/coding-loop/spec.md (`coding-loop/FR-293`, its last sentence)
- [ ] design.md (D5 step 2 and the Migration Plan)
- [ ] tasks.md (2.3: the key adoption in the tick)

## Alternatives considered

- A one-off `mix` task an operator runs after the deploy. Rejected: a step a
  person must remember; a forgotten run leaves every old live loop to be
  stopped as a duplicate.
- Option B. Not recommended: it widens a guard every product's publish runs
  through (`migrations.check` is the gate of all migrations, not only the
  loop's) for one backfill, and a data statement in a deploy runs inside the
  publish's window, where a slow `SELECT` over `loops` holds the deploy. The
  user rule ranks a strict guard that keeps deploys short above a migration
  that holds the rule in one place.

## Decision

By: person
Date: 2026-11-25
Rationale: option A, as recommended, decided by the orchestrator under the owner's standing order of 2026-11-25 ("accept the recommended"). The migration only adds the key table; the watch's tick adopts the keys of live loops that hold none, newest first, after its settle pass. `Lagrange.PlatformMigrationClassifier` stays as strict as it is.
