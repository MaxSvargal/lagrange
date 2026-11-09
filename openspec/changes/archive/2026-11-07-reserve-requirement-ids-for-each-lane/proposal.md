## Why

Parallel lanes ask `mix gatehouse.openspec.id_next` for requirement
ids, and each lane sees only its own checkout, so two lanes cut at the
same time get the same answer. Its own moduledoc says so: nothing is
reserved. MEASURED 2026-11-05 over one orchestration
(`remove-the-places-agents-get-stuck` design, row 8): 50 colliding ids
across 35 change pairs, 13 detections in 7 sessions, 6 renumber commits
on `main`, about 50 tool calls. `hand-back-a-lane-after-a-trial-merge`
renumbers a colliding draft at the trial merge; this change keeps most
collisions from happening.

## What Changes

- `id_next` reserves the ids it prints for the asking branch, in a
  file every worktree of the checkout shares, under a lock, and skips
  the ids other branches hold (`verification/FR-1105`).
- A reservation ends when its id is declared on the base branch or its
  branch no longer exists.
- `--peek` prints the next ids without reserving them.

## Non-Goals

- Renumbering at the trial merge: `hand-back-a-lane-after-a-trial-merge`.
- Changing the `ids` check (`verification/FR-070`) or its next-free
  value; the check stays the backstop for ids chosen by hand.
- Reservations across clones or machines. Lanes are worktrees of one
  clone; another clone is caught by the `ids` check at merge.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1105`.

## Impact

- `gatehouse_openspec`: `Gatehouse.OpenSpec.IdNext`, `mix
  gatehouse.openspec.id_next`, `Gatehouse.OpenSpec.IdReservations`
  (new).
- `<git-common-dir>/gatehouse/ids.tsv` (new, never committed).
