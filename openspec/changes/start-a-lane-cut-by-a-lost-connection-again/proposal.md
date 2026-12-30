## Why

On 2026-12-30 at 15:59 the check host's tunnel to the model died and 14 lanes ended at once. Each agent left `"terminal_reason":"api_error"` in its record and an empty report, and the lane's unit ended with success, so the health probe listed none, no item opened and a person started each lane again. The steward starts a lane again only when a kill ended its unit (`coding-loop/FR-12441`, `packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex:122`).

## What Changes

- **`coding-loop/FR-12472`**: the steward starts a lane whose agent ended on a lost connection or an API error again, once the model answers, at most twice in six hours.

## Non-Goals

- A second start mechanism: the marker, the launch, the bound and the item are those of `coding-loop/FR-12441`.
- The tunnel itself and its probe: `run-the-model-egress-proxy-as-a-loop-host-role` names them.
- A resumed agent session: the lane reads its worktree and goes on, as it does after a kill.
- Writing `NAME.launch`: whoever starts a lane writes it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-12472`.

## Impact

- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex`; `Lagrange.Loop.Agent.Cli.egress/1` becomes public.
- The orchestrator skill's `references/lanes.md`.

## Consumers

- The orchestrator of a host with `lane_reports`: a lost tunnel costs the lanes the time it was down.
  Cost: one `stat` per agent record a pass, and one request to the model's API while a lane is cut.
  Escape hatch: a host without `lane_reports` starts nothing.

## Metric

| Item | Baseline (MEASURED 2026-12-30) | Target |
|---|---|---|
| Lanes of one lost connection that a person had to start again | 14 | 0 |
