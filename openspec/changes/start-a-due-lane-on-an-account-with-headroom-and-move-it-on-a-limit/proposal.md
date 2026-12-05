## Why

The owner asked on 2026-11-25 for proposals to move the orchestrator's routine into the platform and hand it to the steward. The orchestrator starts every lane agent itself: it writes a brief from a template (`~/orch/stewardize-in/mk.py`, `~/orch/stewardize-in/tpl-loopfix.txt`), picks the account (dev1 or dev2 on the shared host) and the model, and runs `~/orch/stewardize-in/launch-lane.sh`, which copies the brief and starts `claude -p` there. Its waiter greps every lane log for the CLI's limit refusal ("You've hit your 5-hour limit") and wakes it; it then moves the lane to the other account by hand ("dev1 at 5h limit, its 3 tasks moved to dev2"). MEASURED 2026-11-25: 14 of the 206 lane logs dev2 wrote since 2026-11-22 end in that refusal; since 2026-11-22 the orchestrator logged 26 lane launch rows and by its own count 34 launches and 9 account-limit moves (lane stewardize-1125, `~/orch/stewardize-1125.md`).

The loop already places its own turns on "the unheld account with the fewest running turns" (`packages/lagrange_loop/lib/lagrange/loop/accounts.ex:5`) and holds an account until its reset after a limit refusal (`packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:5`). Approved `start-a-lane-agent-on-a-host-from-a-brief` starts a lane on a host with the house rules and records it (`openspec/changes/start-a-lane-agent-on-a-host-from-a-brief/specs/coding-loop/spec.md:5`), but leaves "choosing the host, the model or the lane count" to the orchestrator (`openspec/changes/start-a-lane-agent-on-a-host-from-a-brief/proposal.md:22`). A lane agent is not a loop turn: no account count sees it, and no limit hold moves it.

## What Changes

- **`coding-loop/FR-911`: the steward starts a due lane on the account with headroom.** For a plan entry raised with a brief (`coding-loop/FR-910`), under a grant of kind `lane_start` (`coding-loop/FR-904`), the steward picks the account of the host profile's pool that is not limit-held, is signed in, and has the fewest running lane agents and loop turns together, on a host whose 5-minute load per core is under its admission line, and starts the lane there by `mix gatehouse.lane.start` (`coding-loop/FR-830`) with the entry's model. The lane record gains the account. When no account has headroom the entry waits; after 30 minutes of waiting it opens one item for the orchestrator naming each account and why it was passed over. Lane agents count against an account's running turns for every later pick, the loop's included.
- **`coding-loop/FR-912`: a lane that hits its account's limit moves to another account.** When a recorded lane's log ends in the agent CLI's limit refusal, the steward places the limit hold of `Lagrange.Loop.LimitHold` on that account until the refusal's reset, and under a grant of kind `lane_move` restarts the lane on another account with headroom from the same brief, with a note naming the branch tip and the report so far, in the same worktree (`--again`). A lane moves at most twice; a third refusal, or no account with headroom, opens one item for the orchestrator. A billing refusal ("can't use your Claude subscription") moves the lane the same way, and a lane ended by either refusal is never a finished lane (hotfix 2026-12-02, `coding-loop/FR-912/S4`; evidence in `spread-turns-over-one-loops-accounts`, Evidence).

## Non-Goals

- Choosing what to plan or which model a lane needs: the plan entry names them.
- Moving a live loop run between accounts: the pool draft pool-claude-accounts-and-place-runs-across-the-fleet (on lane train34-1125) holds an account fleet-wide; this change reads those holds.
- Writing briefs: the brief is a file the plan entry names.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-911` and `coding-loop/FR-912`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/steward/lane_place.ex` (new): the pick, the start and the move.
- `packages/lagrange_loop/lib/lagrange/loop/accounts.ex`: lane agents in the running count.
- `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex`: a hold from a lane log's refusal.
- `packages/lagrange_loop/lib/lagrange/loop/steward.ex`: the lane pass.
- Tests: `packages/lagrange_loop/test/lagrange/loop/steward_lane_place_test.exs` (new).

The app touched is `lagrange_loop`; the modules are `LanePlace`, `Accounts`, `LimitHold` and `Steward`.

## Consumers

- The steward on the loop host, through `packages/lagrange_loop/lib/lagrange/loop/steward.ex`.
  Cost: an ssh read of each recorded lane's log tail per pass; lane tokens are spent on the owner's accounts.
  Escape hatch: without a `lane_start` or `lane_move` grant it starts and moves nothing.
- The loop's own turn placement, through `packages/lagrange_loop/lib/lagrange/loop/accounts.ex`.
  Cost: a lane agent now takes an account slot the loop would have used.
  Escape hatch: an account without lane agents counts as today.

## Metric

| Item | Baseline (MEASURED 2026-11-25) | Target |
|---|---|---|
| Lane launches and account-limit moves the orchestrator does by hand per day | 12 (34 launches and 9 moves, 2026-11-22 to 11-25) | 0 for plan entries with a brief |
| Lane logs ending in a limit refusal with no restart | 14 of 206 on dev2 | 0 |
| Minutes from a raised plan entry to its lane start | one orchestrator cycle | one steward pass (5) |
