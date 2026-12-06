## Why

The owner, 2026-12-06 (translated): "all of the orchestrator's routine goes into the platform or into the steward". A coder that cannot go on records a `blocked` kind (`packages/lagrange_loop/lib/lagrange/loop/blocked.ex:16`), and the runner asks a person for `needs_person` and `missing_machine`. Many of those causes are states of the machine that a check can read and that go away without a person: a slot's deps behind `mix.lock`, files of a slot owned by another account, a full disk, a gate stopped at its wall time on an overloaded host. Addressed to the person, the steward may not decide them (`packages/lagrange_loop/lib/lagrange/loop/decide.ex:334`), and the orchestrator answers them by hand.

`retry-a-run-parked-on-a-machine-fault` (approved) gives the steward a `retry` action over parks of kinds `harness`, `base_moved` and `stale_approval` (`coding-loop/FR-792` to `FR-795`). These causes have no kind there, and nothing waits for them to clear before retrying.

## Evidence

- Measured by the orchestrator on 2026-12-06: it answered about 25 asks by hand; most were addressed to the person with a machine cause: "missing_machine: slot's deps/lagrange is behind mix.lock", "needs_person: deps/ and _build/ belong to dev1, not claude3; a person has to chown", "disk 458 MiB free", "gate stopped at its wall time of 3600 s" on a host at load 35 to 54. The answer each time was the same: the cause was gone (the host moved, the deps were refreshed), merge main and retry.
- The steward on 130, same day, 24 hours: 5 errors "item is addressed to the person, so the orchestrator may not...".

## What Changes

- **A cause the runner can check is a machine park addressed to the orchestrator (`coding-loop/FR-2061`).** When a run would park on a person, the runner first runs four checks on the run's slot and host and records the first that fails as the ask's `kind`: `deps_behind_lock` (the slot's `deps` differ from its `mix.lock`), `slot_owner` (a file under the slot's `deps` or `_build` owned by an account other than the run's), `disk_floor` (free space on the slot's filesystem under the host's floor) and `host_load` (the gate ended at its wall time while the host's load per core was above `load_per_core`). Such an ask is addressed to the orchestrator, so the steward may decide it; a park whose checks all pass keeps today's addressee.
- **The steward retries once the named check is green now (`coding-loop/FR-2062`).** The `retry` action of `coding-loop/FR-793` takes these four kinds. Before it retries, the steward runs the kind's check again on the host the run's loop now runs on; while it fails, the pass records `waiting: KIND` and takes no retry; when it passes, the retry merges main into the run's branch and starts the task again, bounded by `coding-loop/FR-794`. `deps_behind_lock` and `slot_owner` are cleared by the runner's slot rebuild (`coding-loop/FR-630`) before the retry starts.

## Non-Goals

- Fixing ownership or disk on the host; the checks read, the existing slot rebuild repairs.
- Text matching of a coder's evidence: the kind comes from the runner's checks.
- New addressees.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-2061` and `coding-loop/FR-2062`.

## Metric

- Asks with a machine cause answered by hand: about 25 on 2026-12-06. Target under 3 a day.
- Steward errors "addressed to the person": 5 on 2026-12-06. Target 0.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Runner` (the checks before a person park), a new `Lagrange.Loop.MachineCheck` holding the four checks, `Lagrange.Loop.Steward` (the green check before `retry`).
- No resource or migration.
