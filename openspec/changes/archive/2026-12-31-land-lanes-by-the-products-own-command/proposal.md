## Why

The steward offers the finished tasks of lanes (`coding-loop/FR-12414`), and on 2026-12-30 each of its first five offers was refused for a reason that says nothing about the lane:

- the check host had no free memory, and the pass recorded the busy host as the refusal of the tip, which it then never offers again;
- the mix of the loop host sent the landing command to a check seat, whose clone cannot push to the repository's `main`;
- `mix lagrange.ship` exists only in the platform's own `ops/lib/mix/tasks/lagrange.ship.ex:1`, so in a product the command is not found.

Each lane also went alone, one landing with all its steps per lane.

## What Changes

- **`coding-loop/FR-12438`**: one landing takes up to four lanes, by the command the repository has; a landing the host had no room for leaves each lane as it was for the next pass; the landing command runs on the loop host.

## Non-Goals

- A landing command of its own: `mix gatehouse.hotfix.land` already lands a batch and leaves out the branch that conflicts or is red.
- The route of the mix of the loop host as a whole: `decide-the-loop-host-mix-route-in-elixir` owns it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-12438`.

## Impact

- `lagrange_loop`, `packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex` and `backlog.ex`: the batch, the command, the reading of its lines.
- `lagrange_host`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix`: the two landing commands join those that run on the host.

## Consumers

- The steward of every loop host, for the platform and for each product.
  Cost: a second worktree of a product beside the steward's clone while a landing runs.
  Escape hatch: without `lane_reports` in the host profile the steward lands no lane.

## Metric

| Item | Baseline (MEASURED 2026-12-30) | Target |
|---|---|---|
| Lanes with ticked tasks refused for a busy host or a missing command | 5 of 5 | 0 |
