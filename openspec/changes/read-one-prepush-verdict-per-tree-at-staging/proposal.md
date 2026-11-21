## Why

On 2026-11-19 the orchestrator saw two answers to "did prepush pass on
this tree": the loop host had a green `prepush` for a RESHER main tree,
and the watch's staging step held the same tree with "prepush failed on
X's tree". Observed by the orchestrator, not a timed measurement.

The staging step reads only the checkout's own verdict store
(`packages/lagrange_loop/lib/lagrange/loop/staging.ex:282-290`). With no
row it runs `prepush` in a scratch worktree and records the result
(`coding-loop/FR-320`). That scratch run shares the overloaded Mac, so a
red from load or the environment is recorded as `failed` and is final: no
later row is read, and a host pass of the same tree is never synced in.
`record-one-verdict-per-tree` gives one store with host rows synced as
rows (`gates/FR-050`) and the last row of a tree deciding
(`gates/FR-049`), but the staging step is not one of its readers.

## What Changes

- **Staging reads the tree's newest row, host rows included
  (`coding-loop/FR-575`).** Before it reads the verdict, the staging step
  runs the sync of `gates/FR-050` for the head's tree when a seat is
  configured, and the newest `prepush` row of the tree decides, so a later
  host `ok` clears an earlier local red. A scratch run whose red the
  verdict classes as `env`, `load` or `lost` is recorded `ungraded`, not
  `failed`, and does not hold staging; the step grades again after its
  backoff.
- **The wait line names its row (`coding-loop/FR-576`).** "prepush failed
  on X's tree" becomes "prepush failed on X's tree (SOURCE row, STEP, at
  TIME)", where SOURCE is `local` or the seat the row was synced from, so
  a reader sees which run decided.

## Non-Goals

- Changing the verdict store, its rows or its sync; that is
  `record-one-verdict-per-tree`.
- Changing `coding-loop/FR-361` (staging a product's main from the verdict
  stream); it already reads host rows.
- Moving prepush to the loop host for every push; that is the green ref of
  `deployment/FR-258`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-575` and `coding-loop/FR-576` (added).

## Metric

- Trees held by staging as red while a host `ok` row for the same tree
  exists: 1 on 2026-11-19 (observed). Target 0.
- Local scratch prepush reds classed `env`, `load` or `lost`, per day: no
  baseline; reported.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Staging` (`prepush/3`, `grade/4`, the
  wait line), using `Lagrange.Loop.VerdictClass` for the class of a red.
- `gatehouse`: the sync task of `gates/FR-050` is called; not changed.
