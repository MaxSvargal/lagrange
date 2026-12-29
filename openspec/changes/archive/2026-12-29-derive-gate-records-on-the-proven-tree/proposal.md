> Superseded 2026-11-18 by `record-one-verdict-per-tree`: task 3.4 moves to the one verdict record. Ticked work stands; the change now depends on `record-one-verdict-per-tree`.

## Why

Most red host proofs are bookkeeping, not defects. MEASURED 2026-11-13 on
the loop host (`~/loops/logs/prepush-*.exit` and `.log`): of 98 host
prepushes, 29 were green and 67 red (30% green). Of the 67 reds, about 27
failed on `loop.rehearsal`, because a `rehearsal.txt` recorded an older
tree of `packages/lagrange_loop/lib` than the one proved, and about 17 on
`package_surface`, because a `surface.baseline` on `main` held rows that no
longer held and that the lane's diff did not introduce. So about 44 of 67
reds, two thirds, said nothing about the lane. Each red costs 25 to 90
minutes of host time, 18 to 66 host hours for those 44, and a lane turn
to read the log and re-run.

Both records are files a program writes, and both go stale for reasons
outside the lane:

- A rehearsal records the lib tree hash (`coding-loop/FR-246`). Every
  landing that changes `packages/lagrange_loop/lib` makes the record of
  every other open loop change stale (SCR-002 narrows the key to the
  accounting files, so only a change to those does), and `prepush` judges the whole set
  (`check-only-the-diffs-rehearsals-at-commit`, `coding-loop/FR-360` in
  `judge-every-verdict-against-the-mirror`). `mix lagrange.land`
  rehearses them on its own tree (`coding-loop/FR-266`), but the host
  proves a later tree after a moved base is merged, and a rehearsal needs
  a signed-in agent CLI, which the loop host has and a lane often has not.
- A baseline row goes stale when two landings meet: one removes a
  violation, the other lands without the row dropped. `testing/FR-303`
  fails every later gate on that row, and `testing/FR-1038` lowers rows
  only after a green run, which the stale row prevents.

A stale record on the base also makes the base red for the loop's start
check (`coding-loop/FR-021`), so no loop starts until a person rewrites a
file.

## What Changes

- **The host prepush derives the records on the tree it proves**
  (`coding-loop/FR-389`). Before its first step, `lagrange-prepush`
  rehearses every open change whose record names another tree of the accounting files, in one
  turn (`coding-loop/FR-351`), and rewrites each baseline that holds a
  stale row with the step's `--write`. It applies the result to its
  worktree, proves that tree, and records the pass with the records patch.
  The hand-back and the landing apply the patch as one records commit
  whose tree is the proved tree, so the imported pass matches
  (`testing/FR-1111`).
- **The rehearsal step fails a lane only for its own changes**
  (`coding-loop/FR-390`). In every gate, a stale or missing record fails
  only a change that the diff touches or that a `Change:` trailer names,
  and only when the diff changes the loop's accounting files. A record of
  any other open change that names another tree is a base note, printed
  with the command that refreshes it, never a failure.
- **A baseline step fails a lane only on rows the diff introduces**
  (`testing/FR-1249`). A step that reads a baseline or a ceiling compares
  its findings with the same step's findings at the base. A finding that
  also holds at the base (a stale row, or a violation the base already
  had unlisted) is a base note; only a finding the diff introduces fails.
- Gate freeze: no new gate step. Two existing steps narrow what fails, and
  the host prepush gains a derive phase before its steps.

## Non-Goals

- Changing what a rehearsal records or what makes it stale
  (`coding-loop/FR-246`), or what a baseline row means
  (`platform/FR-040` to `platform/FR-042`).
- Lowering limit rows. `testing/FR-1038` keeps that; this change only
  drops rows that no longer hold and adds none.
- Deriving any other generated file (gettext, the api snapshot, the
  cheat sheets). `testing/FR-1037` owns the commit's writers.
- Pushing from the loop host, or writing any ref there. The patch travels
  with the pass; the landing commits it.
- Rehearsing on a workstation without a signed-in agent CLI.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-389` and `coding-loop/FR-390`.
- `testing`: adds `testing/FR-1249`.

## Impact

- `lagrange_host`: `roles/loop_host/files/lagrange-prepush` (a derive
  phase before the gate, the records patch beside the exit file) and its
  role test.
- `lagrange_ops`: `Ops.LoopRehearsal` (the scope rule of FR-390, base
  notes), `ops/lib/gates.ex` (the step's arguments).
- `gatehouse`: the baseline readers behind `package_surface`,
  `boundary.packages`, `docs.rules` and the `ops/baselines/*.tsv` steps
  (`Gatehouse.Bookkeeping`, `Gatehouse.PackageSurface`), the pass import
  (`mix gatehouse.passed.import --patch`), `mix gatehouse.handback`.
- `gatehouse_openspec`: `mix lagrange.land` applies an imported records
  patch.
- Lanes: a lane stops re-running `mix lagrange.loop rehearse` and hand
  edits of `surface.baseline` for rows it did not touch.

## Metric

- Host prepush reds whose only failed steps are `loop.rehearsal` or a
  baseline step on rows outside the diff: about 44 of 67 on 2026-11-13;
  target 0 over the first 50 host prepushes after landing.
- Host prepush green share: 30% on 2026-11-13; target at least 70%.
- Loop start refusals for a red base whose only finding is a stale
  record: target 0.

## Assumptions

- The loop host's prepush account has a signed-in agent CLI and the
  cheapest model of the loop's model table, as the rehearsal tier needs
  (`coding-loop/FR-246/S3`).
- A pass is keyed by tree (`testing/FR-1111`), so a local commit of the
  same patch on the same parent matches the host's pass.
- `rehearse-each-loop-tree-once` (`coding-loop/FR-351`) lands first: one
  turn serves every stale change on one lib tree.

## Consumers

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush`,
  every host prepush of Lagrange on the dev loop host.
  Cost: one rehearsal turn (one agent call, the cheapest model) when a
  record is stale, and one `--write` per stale baseline, before the steps.
  Escape hatch: `PREPUSH_DERIVE=0` in `prepush.env` skips the derive
  phase; the steps then report base notes instead of failing.
- Lane agents and the orchestrator: a base note replaces a red they used
  to repair by hand.
  Cost: none.
- A product with no `loop.rehearsal` step and no baselines (RESHER):
  nothing changes.
