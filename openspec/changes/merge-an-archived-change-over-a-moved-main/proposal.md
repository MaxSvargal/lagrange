## Why

Prepush 8993abd0 went red with `refresh: 8993abd0 + main f9c5b90d`
conflicts. The host merges the mirror's main into the run's commit and
refuses on any conflict
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:129`).
The train had archived changes that main had meanwhile modified (a
ticked task, a refreshed `rehearsal.txt`): git saw modify/delete on
every one of them, and every `rehearsal.txt` went stale with them. None
of those conflicts needed a person: the train's archive is the newer
fact. The train also waited in the queue while main moved, so the merge
happened on the host, after the seat was taken, not before.

## What Changes

- **A change archived on one side and modified on the other resolves to
  the archive (`coding-loop/FR-658`).** In the host's merge of main and in
  the local refresh, a conflict confined to `openspec/changes/NAME/` where
  one side moved NAME into `openspec/changes/archive/DATE-NAME/` keeps the
  archive: the other side's edits to the moved files are merged into the
  archived copies when the 3-way merge is clean, `rehearsal.txt` takes the
  archive side's, and anything else stays a named conflict.
- **A train merges main and refreshes its records just before its
  prepush starts (`coding-loop/FR-659`).** The lander merges the remote's
  current main into the train with the rule above, rehearses the changes
  the merge made stale, commits the records and pushes that head, so the
  host run starts on a tree that already contains main.

## Non-Goals

- Main moving while the run is in its seat: `deployment/FR-416` and
  `testing/FR-1316` of `refresh-a-queued-prepush-on-a-moved-main`.
- Conflicts outside `openspec/changes/`: they still refuse.
- Rebasing MODIFIED deltas on archive: `rebase-a-modified-delta-at-archive`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: `coding-loop/FR-658` and `coding-loop/FR-659` (added).

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush`: `merge_main()` calls the resolver before it aborts.
- `ops/lib/`: one resolver (a Mix task the script and the lander both run).
- `ops/lib/mix/tasks/lagrange.land.ex`: the refresh before the start.

## Metric

`prepush_reds_from_base_drift`, lower: host prepush runs that ended at
the `refresh:` conflict line or with stale records. Falsified if one more
train goes red for a modify/delete on an archived change.
