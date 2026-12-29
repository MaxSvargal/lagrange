## Why

An orchestrator's hourly tick on 2026-12-29 took five to eight calls of hand-written shell files: both mains, the roll-out, staging, the lanes' hand-backs, the lane queue, the open items. `mix lagrange.loop checkin` (`coding-loop/FR-2037`) is the one command for it, but it names none of those, prints a line for each of 17 dead holders, and took 37 s. Eight failed changes were resumed by eight commands, each its own VM behind one build lock. The watch spends its tick the same way: MEASURED 2026-12-29 the last three ticks of the Lagrange watch took 177 s, 155 s and 263 s against a budget of 30 s, hottest in `Lagrange.Loop.Claims.tend/2` (`packages/lagrange_loop/lib/lagrange/loop/claims.ex:91`), which refreshes 130 claims by 130 pushes. And a loop that ended because its hold was read again is counted a failure on merits, so three sound changes waited for a person.

## What Changes

- **`coding-loop/FR-12410`: the watch refreshes all its claims in one push.**
- **`coding-loop/FR-12411`: `resume`, `answer`, `decide` and `release` take several targets in one call**, one line per target.
- **`coding-loop/FR-12412`: a check-in answers a whole tick**: the hand-backs not on `main`, the queue of lanes, the version each host runs, the last full check, the open orchestrator items, all short.
- **`coding-loop/FR-12413`: a run withdrawn because its hold is read again is no failure on merits**; its change starts again by itself.

All parts are in the package `lagrange_loop`.

## Non-Goals

- A second tick command, or one per host: the hosts' facts come from the records they already write.
- Landing or answering from the check-in: it stays read-only.
- Moving the lane queue of the check host into the platform; that is `start-a-lane-agent-on-a-host-from-a-brief`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-12410` to `coding-loop/FR-12413` (added).
