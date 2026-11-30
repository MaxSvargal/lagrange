## Why

The owner asked on 2026-11-24 for "proposals to automate platform processes, make work with the platform faster and more efficient". The orchestrator met this by hand: a landing train copied `deps/` from a warm checkout, merged a branch that raised ash in `mix.lock` (3.37.2 to 3.38.0, the advisory bump of `ashcve-lg-1124`), and the train's `mix gatehouse.openspec.check` died with `Unchecked dependencies for environment test: * ash (Hex package) lock mismatch: the dependency is out of date. To fetch locked version run "mix deps.get"` and `** (Mix) Can't continue due to errors on dependencies` (the output file `~/orch/train11-1124-check.log`, written 2026-11-24 08:44). The fix was one `mix deps.get`; finding out cost a failed run and a person's read of its log.

`admit-only-ready-worktrees` (`coding-loop/FR-691`) is approved, its task 1.1 ticked, and built as `Lagrange.Loop.Ready` (`lagrange@61469e52a:packages/lagrange_loop/lib/lagrange/loop/ready.ex:28-34`). Its only caller is the gate run: `Gate.check/4` calls `Ready.check/2` for a local run (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:172-173`). A worktree that a train or a lane makes, or that a merge changes after it was made, never meets it.

### Open changes matched

- `admit-only-ready-worktrees` (main, approved, `coding-loop/FR-691`, `FR-692`): the readiness check before a gate seat. This change cites it and does not edit it. It moves nothing out of FR-691: the check's lock and build part becomes one shared module that FR-691's path and the new callers share.
- `warm-a-worktrees-build-from-a-sibling` (archived, `testing/FR-1326`, `FR-1327`): `Warm.warm/2` copies a warm build only when the two locks are equal at creation, and `mix gatehouse.worktree.check` reads the build's links. Neither fetches dependencies or runs after a later merge.
- `fetch-dependencies-when-the-lock-moves` (main, approved, `coding-loop/FR-569`) and `keep-the-loop-checkout-ready-before-a-command-runs` (main, approved, `coding-loop/FR-741`): the loop's own checkout when its watch moves it. A train or lane worktree is not that checkout.
- `land-a-host-proven-train-in-one-command` (main, approved, `coding-loop/FR-649`, unbuilt): builds a train in one worktree. Its command is a caller this change names, so the check is in it when it lands.
- Searched `origin/draft/*`, `origin/lane/*`, `origin/land/*` and `origin/loop/*` for a change that names `lock mismatch`, `deps.get` and a train or lane worktree: none (design.md, `## Evidence`).

## What Changes

- **`coding-loop/FR-832`: a worktree a lane or train makes is ready, and stays ready across a merge that moves `mix.lock`.** `mix gatehouse.lane.new` runs the readiness check after its preparation; the lander runs it after a merge or rebase whose range changed `mix.lock` (`Steps.merge/4` and `Steps.rebase/2`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex:146` and `:194`); the train command of `coding-loop/FR-649` runs it after each merge it makes; the loop's `Worktree.create/5` runs it after placing a worktree (`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:60-66`). Dependencies that do not match the lock are fetched once and checked again, as FR-691 does; only a failed fetch refuses, with the cause named.
- **`coding-loop/FR-833`: one check, one command.** The lock and build part of `Lagrange.Loop.Ready` moves to `Gatehouse.OpenSpec.Ready` (gatehouse_openspec, which lagrange_loop already depends on), and `Lagrange.Loop.Ready.check/2` keeps its disk part and calls it, so a gate run behaves as FR-691's scenarios say. `mix gatehouse.worktree.ready [DIR]` runs the same check by hand and exits 1 naming the cause.

## Non-Goals

- Changing the seat order, the queue or the disk floor: FR-691.
- Fixing a compile error or a wrong lock: the check fetches what the lock names and refuses only a failed fetch.
- A product's own `deps` policy: the check runs `mix deps.get` in the worktree, as FR-691 does.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-832` and `coding-loop/FR-833`, the readiness of lane, train and loop worktrees.

## Impact

- Apps: gatehouse_openspec, lagrange_loop.
- Code: new `packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex` and `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.worktree.ready.ex`; calls in `lane_new.ex`, `land/steps.ex`, `packages/lagrange_loop/lib/lagrange/loop/worktree.ex`; `ready.ex` of lagrange_loop delegates.
- Tests: new `packages/gatehouse_openspec/test/gatehouse/open_spec/ready_test.exs`; `packages/lagrange_loop/test/lagrange/loop/ready_worktree_test.exs` stays unchanged.
- Operator: a train that merges a lock bump fetches its dependencies and goes on.

## Consumers

- The orchestrator's trains and lanes on any host: a merge that moves `mix.lock` no longer ends in `Can't continue`. Cost: one `mix deps.get` the next command would have needed. Escape hatch: `--no-ready` on `mix gatehouse.lane.new`.
- The loop's worktrees (`Lagrange.Loop.Worktree`): the check after placement. Cost: the same. Escape hatch: `ready: false` as for a gate run.
