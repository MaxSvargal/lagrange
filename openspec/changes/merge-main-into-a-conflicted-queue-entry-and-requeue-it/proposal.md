## Why

When a train forms, an entry whose branch does not merge onto the base is aborted and held with its conflicting paths (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land/train.ex:148`). Nothing happens to it after that. On 2026-11-26 to 2026-11-28 the orchestrator resolved every such entry by hand: it read the held entry, launched a merge lane (sonnet or opus) with a brief, waited for its done marker, then requeued the merged branch and moved the old entry aside. The steps vanish with the session; a held conflict waits until someone looks.

Approved changes stop short of this case: `coding-loop/FR-765` (`automate-the-orchestrators-routine-found-on-1123`) starts a resolver for a loop run's base conflict, `coding-loop/FR-956` (`merge-main-into-a-lane-branch-past-its-age-limit`) merges main into an old lane branch at its push, and `coding-loop/FR-364` (`answer-the-loops-repeated-asks-by-rule`) answers a loop ask whose paths all have a merge driver. None acts on a queue entry held for a conflict.

## Evidence

- decisions-tail.tsv: 22 lines name a train conflict and its hand resolution, for example `2026-11-27T05:11Z kitmerge-1127` (train75 conflict on archive/INDEX.tsv, merge lane launched), `2026-11-27T05:29:05Z msgmerge-1127`, `2026-11-28T01:32Z rsconf-1128` (two held entries blocking six changes), `2026-11-28T03:50:11Z rsconf-requeue`, `2026-11-28T08:23Z lane merges1128-1128` ("one agent for merge conflicts", four entries).
- `2026-11-27T02:05:57Z train69-1127`: add/add conflicts on 12 rehearsal.txt files because the train's base clone had only two of the merge drivers; approved `register-every-merge-driver-in-train-and-loop-clones` (`coding-loop/FR-1574`) covers the drivers.
- `2026-11-27T05:11Z gapfix5wave`: an entry conflicting with an unlanded wave branch was held until the wave landed, then merged by one lane.

## What Changes

- **`coding-loop/FR-1623`: a held conflict entry whose paths the merge drivers resolve is merged and requeued by the lander.** After a train forms, for each entry held for a conflict, the lander merges the current base into the entry's branch in a scratch worktree of the base clone with every registered merge driver. When no conflict is left it commits the merge (subject `Merge main into BRANCH`, through the repository's commit hook), pushes it to the entry's branch as a fast-forward and puts the entry back at its old place with the new head; a merge that leaves conflicts is aborted and the entry stays held with its paths.
- **`coding-loop/FR-1624`: a conflict the drivers leave starts one resolver lane per group of entries.** Entries held for conflicts the drivers leave are grouped by shared conflicting paths. Under a grant of kind `lane_start` (`coding-loop/FR-904`, `FR-911`) the steward starts one lane per group with a generated brief (the entries, their heads, the base, the paths, and the rule to keep both sides' intent and prove the merge on the check host), records the lane, and on its done marker with a pushed head that descends from the entry's head and from the base, requeues the entry with that head and supersedes the held one. Without the grant it opens one inbox item `conflict:GROUP` naming the brief's path.

## Non-Goals

- Resolving a conflict in the lander itself beyond the merge drivers: a path no driver covers goes to a lane.
- Rebasing or force-pushing a branch: only merge commits, as `coding-loop/FR-956` says.
- An entry conflicting with an unlanded branch other than the base (a wave): approved `supersede-queued-ancestors-and-lift-holds-when-their-cause-lands` (`coding-loop/FR-954`) holds it by its cause.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1623` and `coding-loop/FR-1624`.

## Metric

- `conflict_entries_requeued_by_hand`: held conflict entries requeued by a hand decision: 22 lines in 300 decisions (2026-11-26 to 2026-11-28). Target 0.

## Impact

- Package `gatehouse_openspec`: `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/train.ex` (after `form/3`), `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex` (requeue at the old place), tests in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_conflict_test.exs`.
- Package `lagrange_loop`: the steward's lane start for a conflict group (`packages/lagrange_loop/lib/lagrange/loop/steward.ex`) and its brief template, tests in `packages/lagrange_loop/test/lagrange/loop/steward_conflict_test.exs`.

## Consumers

- The land queues of Lagrange and RESHER: `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/train.ex` holds conflict entries today and leaves them.
- The steward on 130 (`packages/lagrange_loop/lib/lagrange/loop/steward.ex`): starts the resolver lanes the orchestrator starts by hand.
- The orchestrator: reads `conflict:` items only where no grant lets the steward act.

Cost: about 3 tasks over two packages, one lane session per conflict group (one sonnet lane per group in the hand practice).
Escape hatch: `land: [conflict_merge: false]` leaves held conflict entries as today; without a `lane_start` grant the steward only opens the item.
