## Why

Finished lane branches of two repositories land today through three personal scripts on the check host. They hold the lock, merge each branch, repair what the unions leave, compile, check and push. `mix gatehouse.hotfix.land` (`packages/gatehouse/lib/mix/tasks/gatehouse.hotfix.land.ex:38`) lands one checked-out branch, and `mix lagrange.ship` exists in one repository only and builds once per branch. So a batch has no platform command, and what the scripts repair is written down nowhere a test reads.

## What Changes

- `mix gatehouse.hotfix.land BRANCH...` lands the named branches as one batch (`landing/FR-009`): one landing at a time per repository, each branch merged, a branch that conflicts skipped and named, generated files rewritten, landed files formatted, one compile and one static check over all of them, one fast-forward push.
- A `main` that moved during a landing, of one branch or of a batch, is merged and proved again, three times in all.
- A product names its generated files in `merge_writers:` and its heavy check in `land: [prove: COMMAND]`, both in `.gatehouse.exs`; the check is queued after the push and not waited on.
- `Gatehouse.MergeDrivers.regenerate/2` also rewrites a generated file that two branches changed. The driver keeps the merge base's text there, so the file equalled the old one and landed stale.
- The merges rely on `coding-loop/FR-1574` of `register-every-merge-driver-in-train-and-loop-clones`: each fetch registers the merge drivers and a missing one stops the batch before its first merge.

## Non-Goals

- Choosing which branches are ready: the caller names them.
- Resolving a conflict: the branch goes back to its lane.
- Removing the loop's trains or `mix lagrange.ship`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: `landing/FR-009` (a batch lands through the one landing command of `gatehouse`).
