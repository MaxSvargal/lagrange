## Why

The owner's goal of 2026-11-25 is a loop that never gets stuck and needs
no orchestrator hand step. On 130.17.17.61 the Lagrange loop checkout's
local `main` diverged from its mirror on 2026-11-23 at 11:59 UTC and was
still diverged on 2026-11-25 at 09:00 UTC, about 45 h (MEASURED, design.md
`## Evidence`): 4 local-only landing commits of the loop's own runner
(`Bind-drawn-pages-to-the-generated-backend` archive and repairs, ending at
717f32497) against 314 commits only on the mirror. The watch sees it
(`packages/lagrange_loop/lib/lagrange/loop/git.ex:145`), keeps the local
branch and opens one `diverged` item for the orchestrator
(`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1454`), then keeps
starting every new run on the stale local commit. All 7 live loop runs on
2026-11-25 were based on 717f32497. Nothing repairs the base, and nobody
answered the item in 41 h.

The approved `wake-the-orchestrator-when-local-main-is-ahead-of-the-mirror`
(`coding-loop/FR-595`, `coding-loop/FR-596`) only tells the orchestrator,
and only on a host with a `handback:` remote; `keep-claims-and-runs-in-step-with-main`
(`coding-loop/FR-615`) reads finished work from the mirror but does not
move the base. This change makes the watch heal the base itself.

## What Changes

- **`coding-loop/FR-881`: the watch rebuilds the loop's own local-only
  commits on the mirror.** When the base diverged and every local-only
  commit was written by the loop's runner identity, the watch moves the
  local base to the upstream commit, keeps the old local tip under
  `refs/loop/diverged/<time>`, and puts the local-only commits on a land
  branch that lands through the loop's land path like any task commit.
- **`coding-loop/FR-882`: no run starts on a stale diverged base.** While the
  base is diverged and not yet healed, new runs start from the upstream
  commit, and the run's `loop_started` event names both commits.
- **`coding-loop/FR-883`: a divergence the watch cannot heal goes to a person
  with its age.** A local-only commit the runner did not write, or a land
  branch that conflicts, keeps the local base and opens one `diverged`
  item for the person (not the orchestrator), naming the commits, their
  authors and the age; the item's reason is revised each hour with the
  age, and it closes itself once the base is healed.

## Non-Goals

- Pushing a person's or a lane's commit from the loop host: only the
  runner's own commits are rebuilt.
- The priority commits on a detached HEAD
  (`commit-a-steer-outside-its-database-transaction`, approved).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-881`, `coding-loop/FR-882`, `coding-loop/FR-883`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/git.ex`: the diverged result
  carries each local-only commit's author.
- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`: heal, base choice for
  new runs, the person item.
- Tests: `packages/lagrange_loop/test/lagrange/loop/heal_diverged_base_test.exs`
  (new).

The app touched is `lagrange_loop`; the modules are `Git` and `Watch`.

## Consumers

- The coding loop's watch on 130.17.17.61,
  `packages/lagrange_loop/lib/lagrange/loop/watch.ex`.
  - Cost: one land branch per divergence; the old local tip stays under a
    ref until gc.
  - Escape hatch: `heal_diverged: false` in the loop settings keeps today's
    item only.

## Metric

| Item | Baseline (MEASURED 2026-11-25) | Target |
|---|---|---|
| Minutes from a divergence to a base runs start from that holds the mirror | 2700+ (open) | under 30 |
| Hand steps per divergence | 1 orchestrator lane (loopsync) | 0 when only runner commits diverge |
