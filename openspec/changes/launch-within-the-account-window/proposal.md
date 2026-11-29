## Why

The owner directed on 2026-11-28 (translated): "Analyse the loop agents' work, fix all errors, resolve all problems, automate the processes."

On 2026-11-28 the 5-hour window of the dev1 agent account was spent in about 1.5 hours by 11 opus lanes plus the loop's own turns. At 19:05Z every lane stopped with "You've hit your limit" and each needed a timed resume by hand. Nothing refused or deferred the launches that the window could not hold: the lane launcher starts a lane by the brief and the account name alone, and the loop reads an account's use only after a turn is refused (`packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:165`).

The data to decide earlier already exists, unused for launches:

- `Lagrange.Loop.LimitHold.uses/0` returns each account's last reported `utilization` and `rateLimitType` from its newest `rate_limit_event` (`packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:115`, written at `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:105`).
- Each model call's usage is in the turn stream (`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:14`) and the transcript (`packages/lagrange_loop/lib/lagrange/loop/agent/transcript.ex:57`).
- The `limits` verb (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1371`) reports only the turn count limit, not the account window.

## What Changes

- **A launch reads the account's window (`coding-loop/FR-1876`).** Before a loop turn or a lane starts on an account, the launch reads the account's remaining window from `LimitHold.uses/0` and the usage records of turns started in the window, and compares it with the brief's expected token cost. A launch the window cannot hold is deferred until the window's reset (or refused when the caller asks for a refusal), with the reason and the reset time in the loop's status. A turn already running is never cut.
- **Mechanical work takes the cheaper model when the window is short (`coding-loop/FR-1877`).** When the remaining window is under the share of one launch of the briefed model but holds a launch of sonnet, a launch of a task marked mechanical (draft, merge, id, doc work, no code logic) is made on sonnet and the choice is recorded; other tasks wait.
- **The operator is told once per window (`coding-loop/FR-1878`).** The first deferral in a window raises one alert item naming the account, the deferred launches and the reset; later deferrals in the same window add to its count, not a new item. The alert resolves at the reset.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1876`, `coding-loop/FR-1877`, `coding-loop/FR-1878` (added).

## Non-Goals

- Moving a lane that already hit its limit to another account (`coding-loop/FR-912`, approved).
- Choosing among accounts by running lanes (`coding-loop/FR-911`, approved): this change adds the window and the cost to that pick, it does not replace it.
- Weekly pacing: `coding-loop/FR-070` keeps the weekly forecast advisory and a server loop spends to the hard limit. This change holds only a new launch to the 5-hour window, a direction the owner gave on 2026-11-28 after the lost hour; if the owner wants the weekly rule kept strictly, a spec change request narrows FR-070 to the weekly window.

## Metric

- Lanes stopped by "You've hit your limit" with no earlier deferral: 11 on 2026-11-28 (19:05Z). Target 0 deferred-able launches started into a window that cannot hold them.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex`: a window reader over `uses/0`.
- A new `packages/lagrange_loop/lib/lagrange/loop/launch_window.ex` and its test file.
- `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`: the once-per-window alert.
- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: `limits` prints each account's window.
