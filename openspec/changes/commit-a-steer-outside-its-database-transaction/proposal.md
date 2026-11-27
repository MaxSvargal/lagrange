## Why

`mix lagrange.loop priority CHANGE N --by orchestrator --rev R` fails on a
loop host while leaving its commit behind, and even a priority it does
commit never reaches the base the watch reads.

1. **The database transaction is held across the hooks.**
   `Lagrange.Loop.Steer.apply_at/6` opens `Ash.transact`, updates the
   `Subject` row filtered on `rev`, and runs the effect inside the same
   transaction
   (`packages/lagrange_loop/lib/lagrange/loop/steer.ex:171-191`, the effect
   at `packages/lagrange_loop/lib/lagrange/loop/steer.ex:185`). For
   `priority` the effect is `Lagrange.Loop.Priority.set/4`, a `git commit`
   through the product's hooks
   (`packages/lagrange_loop/lib/lagrange/loop/steer.ex:73-75`,
   `packages/lagrange_loop/lib/lagrange/loop/priority.ex:43`,
   `packages/lagrange_loop/lib/lagrange/loop/git.ex:19`). For an orchestrator
   the hook runs a full precommit, which takes minutes. The repo starts with
   no `timeout` of its own
   (`packages/lagrange_loop/lib/lagrange/loop/repo.ex:24-35`,
   `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:524-526`), so
   DBConnection's 15000 ms checkout limit kills the connection during the
   hook. The commit is made, the transaction rolls back, and the command ends
   `** (Mix) unknown error: :rollback`. The row keeps its `rev` and old
   value.
2. **A repeat is refused, not settled.** The repeat passes the `rev` check
   (the row never moved). `Priority.set/4` writes the same bytes, and
   `git commit` runs the hooks again and then exits 1 with `nothing to
   commit`. That is reported as `the commit was refused`
   (`packages/lagrange_loop/lib/lagrange/loop/priority.ex:37-51`). The
   `already applied` answer only covers a repeat that is one `rev` behind
   a row that did move
   (`packages/lagrange_loop/lib/lagrange/loop/steer.ex:193-204`).
3. **The commit never reaches the base the watch reads.** The watch orders
   starts from the metadata of the `main` commit, which it reads in a
   separate detached view
   (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:76-86`,
   `packages/lagrange_loop/lib/lagrange/loop/watch.ex:970-984`).
   `Priority.set/4` commits on the checkout's `HEAD`, wherever that points.
   `Land.follow/3` only fetches and moves the local base onto origin's
   (`packages/lagrange_loop/lib/lagrange/loop/land.ex:160-171`,
   `packages/lagrange_loop/lib/lagrange/loop/land.ex:243-249`), so nothing
   publishes the commit. `mix lagrange.loop roadmap` reads the checkout's
   working tree
   (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:342-343`), so it
   shows a priority that the watch never sees.

On 2026-11-23 the Lagrange loop on `dev1` hit all three. Its checkout holds 2
priority commits from today and 14 from 2026-11-22. None of them is on any
branch, and none of their values is on `origin/main` (design, Evidence).

## What Changes

- **`coding-loop/FR-799`: a steer's effect runs outside any database
  transaction.** The command reads `rev`, runs the effect, and then records
  the steer in one short conditional update on that `rev`. No connection is
  checked out while hooks run.
- **`coding-loop/FR-800`: the base's file is the truth, and the row is
  reconciled to it.** If the record fails after the commit, the command
  undoes the commit while it is unpublished; otherwise it names the commit.
  The next steer on the subject first records the base's order when it
  differs from the row's value, with a `steer_reconciled` event.
- **`coding-loop/FR-801`: setting the value already on the base is
  `already applied`.** No commit is made, no hook runs, and the exit status
  is 0.
- **`coding-loop/FR-802`: a priority commit lands on the base.** The commit
  is made on the base the watch reads, in a temporary worktree of its tip,
  and published to origin with a lease. The checkout's `HEAD` is never
  used. If the publish is refused, the local base is left as it was and the
  command fails, naming the refusal.

## Non-Goals

- How long the hook takes: approved `judge-a-priority-commit-by-its-metadata-alone`
  (`coding-loop/FR-791`) shortens the gate for a loop-state tree. This change
  is correct with either hook length.
- Serving `priority` from the watch (`coding-loop/FR-757`, approved
  `cut-the-orchestrators-load-found-on-1122`): the served command calls the
  same `Steer.priority/4` and inherits this change.
- `limits`: its effect writes a file and runs no hook, but it takes the same
  path and needs no separate rule.
- Recovering the 16 stranded commits on `dev1`: the orchestrator restores
  those priorities through the platform once this change lands, or through a
  person's commit before then.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-799` to `FR-802` (added). They refine how
  `coding-loop/FR-207` applies a steer and where `coding-loop/FR-055`'s
  commit lands.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/steer.ex`: `apply_at/6` split
  into read, effect, and record; a reconcile step before the read.
- `packages/lagrange_loop/lib/lagrange/loop/priority.ex`: commits in a
  temporary worktree of the base, publishes with a lease, and answers
  `:already_applied` for an unchanged file.
- New tests under `packages/lagrange_loop/test/lagrange/loop/` (tasks.md).

## Consumers

- The Lagrange and RESHER loops on `dev1`, through the orchestrator's
  `priority` command. Cost: one `git push` per priority. Escape hatch: none
  needed, because the old path never reached the base.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Priority commits that reach `origin/main` | 0 of 16 (MEASURED 2026-11-23) | all applied ones |
| `priority` runs ending `:rollback` with a commit left behind | 2 of 2 today (MEASURED 2026-11-23) | 0 |
| Repeat of an applied value | `the commit was refused`, exit 1 | `already applied`, exit 0 |
