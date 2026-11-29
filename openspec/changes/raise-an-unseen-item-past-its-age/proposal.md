## Why

On 2026-11-19 the orchestrator found inbox items that had waited for hours
with no one told: a stall item (`coding-loop/FR-272`) and the RESHER asks
behind an idle watch. The inbox reaches a person through two paths, and
both can be silent:

- `Lagrange.Loop.Inbox.alert/3` runs the product's `on_wait` command, and
  `notify/3` returns `{:error, :missing}` when it is unset
  (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:399-404`). The
  default is `on_wait: nil` (`packages/lagrange_loop/lib/lagrange/loop/config.ex:115`).
- The idle digest is sent once per base commit (`inbox.ex:349-365`,
  `coding-loop/FR-025`). An item opened after the digest of the current
  commit waits until the base moves, which is never while the watch is
  stuck on it.

The host has an alert channel that works without `on_wait`
(`LAGRANGE_REACT_ALERT`, `idle_red_alarm.ex:148`), used today only for a
red verdict. Observed by the orchestrator, not a timed measurement.

## What Changes

- **An item past its age is raised (`coding-loop/FR-573`).** An open item
  addressed to the orchestrator or a person (an ask, a stall, an idle seat,
  a parked failure) that is older than `health: [escalate_minutes:]`
  (default 60; 0 for a health item, which is raised at once) is sent
  through `on_wait`, through `LAGRANGE_REACT_ALERT` when set, and put first
  in the next brief, carrying its recommended answer. It is sent again
  every `escalate_repeat_hours` (default 4) while it stays open. With no
  channel set, the watch records `alert_unrouted` and `status` prints a
  `warning:` line naming the item.
- **Ask age is a figure (`coding-loop/FR-574`).** `metrics` shows per day
  the open-item age p50 and max and the count over `escalate_minutes`;
  `status` and the brief show the oldest open item's age in minutes.

## Non-Goals

- Answering an item. The orchestrator or the person still decides; with a
  standing policy the steward's rules answer, as today.
- A new channel. `on_wait` and `LAGRANGE_REACT_ALERT` are the two the
  platform already has.
- The idle-host case of `notice-a-loop-host-idle-behind-asks`; this rule
  raises one item by its age whether the host is idle or not.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-573` and `coding-loop/FR-574` (added).

## Metric

- Oldest open orchestrator or person item, minutes: several hours on
  2026-11-19 on the RESHER watch (observed from `status`; task 3.1 records
  the figure as `MEASURED <date>`). Target at most `escalate_minutes` plus
  one tick before the item is sent.
- Items whose escalation found no channel (`alert_unrouted`): no baseline;
  target 0 on each host.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Inbox` (the escalation pass, the
  `alert_unrouted` event), `Lagrange.Loop.Watch` (calls the pass each
  tick), `Lagrange.Loop.IdleRedAlarm` (its channel reused),
  `Lagrange.Loop.Config` (`health: [escalate_minutes:,
  escalate_repeat_hours:]`), the `metrics` and `status` tasks, the brief.
- Related, not dependencies: `notice-a-loop-host-idle-behind-asks`,
  `keep-the-inbox-to-decisions` (`coding-loop/FR-424` shows an item's age),
  and the branch-only `apply-a-decided-ask-from-the-watch`
  (`coding-loop/FR-491` counts asks open over 1 h).
