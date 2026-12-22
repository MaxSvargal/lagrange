## Why

Owner 2026-12-22: a fault of the environment never waits for a person. When a check fails because of the environment, the run tries again by itself, and a run that waits for an answer holds no slot another change could use.

On 178 that day an environment fault met at the runner's commit parked at once: the bounded retry of `coding-loop/FR-1943` ran after a coder turn only (`packages/lagrange_loop/lib/lagrange/loop/runner.ex`, `retry_check` and `refused`). A park of kind `harness` in a loop that went on with other tasks was never retried, since the watch read only changes whose newest loop had ended (`machine_parks.ex`, `heads`). The watch counted a slot as free while a started loop still waited for it, so each tick could start one more loop for the same slot, and answers and repairs of main did not ask for room at all (`watch.ex`, `slots` and `deliveries`). A loop waiting in the land queue was judged a hung turn. A worktree with an unbuilt native dependency was refused with the command that mends it.

## What Changes

- **One retry rule.** The runner's commit retries an environment fault under the rule of the turn's check (`coding-loop/FR-10471`).
- **A machine park resumes in a live loop**, and reaches the inbox only when its tries are spent (`coding-loop/FR-10472`).
- **A slot waited for is not free**, for a loop, an answer or a repair of main, and a live loop takes its own runs' answers in its one slot (`coding-loop/FR-10473`).
- **A wait for the lander or a slot is no hung turn**, up to the silence bound (`coding-loop/FR-10474`).
- **An unbuilt native dependency is compiled once** before a worktree is refused (`coding-loop/FR-10475`).
- Superseded in open changes, for the orchestrator to carry at their archive: the last clause of `coding-loop/FR-1943/S2` (`settle-mechanical-stops-before-an-ask`: one raised item counted twice; the inbox now holds none until the tries are spent), and the count of free slots in `coding-loop/FR-588` (`free-the-slots-parked-loops-hold`).

## Capabilities

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-10471` to `coding-loop/FR-10475`.

## Non-Goals

- More slots, a new setting, a new table or a new process.
- The slot return at a loop's end, which already holds (`coding-loop/FR-587`).
- A hand-started `run --unit`, which still waits in line in a full pool.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/`: `runner.ex`, `watch.ex`, `machine_parks.ex`, `main_repair.ex`, `inbox.ex`, `store/announce.ex`; `packages/gatehouse_openspec/lib/gatehouse/open_spec/worktree_ready.ex`.
- On a host with no watch, a `harness` park shows in `mix lagrange.loop status` and not in the inbox.
