## Why

On host 178 on 2026-12-08 loop slot 3 (`/home/gate/loops/_loop/slots/<product>/3`) took a branch whose `mix.lock` pins lagrange 755c9d4 while its `deps/lagrange` stayed at f1d9fe9, the commit the previous branch's lock pinned. Every mix task of the turn failed with "lock mismatch: the dependency is out of date", the turn hook refuses `mix deps.get` to the agent, and the coder filed a `missing_machine` ask to the person. Change 15 and the 08 chain behind it stalled for hours; slot 6 had the reverse. The owner asked that a lock mismatch never reach an agent turn or become a person ask. See design.md, Evidence.

## What Changes

- **`coding-loop/FR-2241`: before a run's first turn and an answer's turn, the runner brings each git dependency under `deps/` to the commit `mix.lock` names, from a local source first, else by its own refetch, records `slot_deps_synced`, and parks the run for the orchestrator when it cannot.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-2241 (added).

## Non-Goals

- Hex dependencies: their mismatch is `deps.get`'s at the slot's preparation (`coding-loop/FR-447`).
- A dependency `deps/` lacks: the preparation fetches it (`coding-loop/FR-447`, `coding-loop/FR-448`).
- The turn hook's refusal of `mix deps.get` stays.

## Metric

- Person asks of kind `missing_machine` whose text holds "lock mismatch" on 178: at least 1 on 2026-12-08, target 0.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/slot_deps.ex`: the comparison, the local fetch and the refetch fallback.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: the call before a task's first turn and an answer's turn, the event and the park.
- `packages/lagrange_loop/test/bring_a_slots_git_deps_to_its_lock_before_a_turn_test.exs`: the tests of bring-a-slots-git-deps-to-its-lock-before-a-turn.
