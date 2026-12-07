## Why

On 2026-11-28 the steward's decision log on the loop host 130 held 622 `result`
rows, all `failed: no model runner for the steward on this host`
(`packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:80`), from
2026-11-19T19:47:55Z to 2026-11-28T09:47:04Z, and not one `ok`. Nothing told
anyone for 9 days. The same morning `lagrange-scratch@dev1.service` had failed
at 02:08:56Z with exit 1, and the brief of this lane counts 49 transient
`lagrange-answer`, `decide` and `stop` units of dev1 failed since 2026-11-21,
all unseen. The orchestrator's only watch was a script in its own session's
scratch directory, gone with a new session. The owner's order of
2026-11-28 09:45Z (translated): "You must watch the steward; you need alerts or
monitoring that warn you about problems so you can fix them at once." and
"Automate every possible process on the platform instead of manual steps that
vanish with a new orchestrator session."

The platform already has the pieces, unconnected to these failures: the
watch's health items (`packages/lagrange_loop/lib/lagrange/loop/health.ex:23`,
`coding-loop/FR-272` to `FR-274`, `FR-431`), the inbox's keyed items and its
`on_wait` command (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:48`,
`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:444`), and the steward's
digest items kept under the repository's name
(`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:72`, `coding-loop/FR-516`).
None of them reads the steward's results, a failed unit or a timer, and they
run inside the watch, so a stopped watch reports nothing.

## Evidence

- 2026-11-28, loop host 130: see Why.
- Measured by the orchestrator on 2026-12-06: the loops moved from 130 to 178, and for hours the steward on 130 read 130's stale loop database while 178 had no steward ("policy: cannot read: no such file or directory"). Nothing alerted: the steward's results were not failures, and 178 had no steward to fail. The steward's placement and its alert on a database no loop runs against are the draft `run-the-steward-wherever-the-fleet-runs-loops`.

## What Changes

- **`coding-loop/FR-1616`: a health pass.** `mix lagrange.loop health` checks
  the steward's last results (a streak of 5 failures; no success in 24 hours),
  the failed system units and each loop account's failed user units (folded by
  unit family), every watch's last tick (older than 3 periods), runs waiting
  on an ask for 30 minutes, and lagrange timers that missed 2 periods. Each
  finding has a stable key, a cause line, its evidence path and a suggested
  act. The watch records each tick's time and interval for it.
- **`coding-loop/FR-1617`: each finding is one alert item.** Kind `alert`,
  addressed to the orchestrator, keyed by the finding, kept under the
  repository's name so every checkout lists it, sent through `on_wait` once,
  closed with a `resolved` event when its check passes again. `status` prints
  open alerts first; `inbox --wait SECONDS` (named by approved
  `coding-loop/FR-410`, not built) blocks until an orchestrator item opens.
- **`deployment/FR-1616`: the role runs it every 2 minutes.** The `loop_host`
  role installs a root collector of failed units and timers and a
  `lagrange-health` service and timer that run the pass as the steward in its
  checkout.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1616` and `coding-loop/FR-1617`.
- `deployment`: adds `deployment/FR-1616`. `deployment/FR-1617` is reserved for
  the check host's units (task 4.1), not written until design D6 is decided.

## Non-Goals

- Sending alerts outside the loop (Telegram, healthchecks): that is the alarm of
  approved `act-on-every-red-verdict-at-once` (`coding-loop/FR-356`, design D8)
  and the escalation of approved `raise-an-unseen-item-past-its-age`
  (`coding-loop/FR-573`), which raise an open item past its age; an `alert`
  item is one of the items they raise.
- Repairing what a finding names. Each finding suggests an act; acting is the
  orchestrator's, or a later steward policy entry's.
- Collecting ended units (`coding-loop/FR-662`, approved, unbuilt): once it
  resets the outcome units the watch ends, their family findings resolve.

## Metric

- Hours from an automaton's first failure to an open alert item: 216 for the
  steward (2026-11-19 to 2026-11-28), target under 0.1 (one 2-minute pass).
  Falsified by a steward log ending in 5 failed results with no open
  `alert:steward:failing` item 10 minutes after the last one on a host with the
  timer enabled.

## Impact

- App `lagrange_loop`: `Lagrange.Loop.HealthPass` and
  `Lagrange.Loop.HealthPass.Units` (new), `Lagrange.Loop.Inbox` (`items/1` lists
  `alert` items of the repository name, `wait/3`), and the mix task: the
  `health` verb, `inbox --wait`, the alerts block first in `status` and the
  tick record of `watch`. The store's
  `Item`, `Event` and `Setting` resources are used as they are; no migration.
- App `lagrange_host`: the `loop_host` role's `lagrange-health-units`,
  `lagrange-health.service`, `lagrange-health.timer` and `tasks/health.yml`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs` and
  `packages/lagrange_host/test/loop_host_health_test.exs` (new).

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/inbox.ex`: the orchestrator, which
  reads `inbox`, `inbox --wait` and `status` in any checkout of the repository.
  Cost: one Mix boot every 2 minutes on the loop host, as the steward.
  Escape hatch: `lagrange_health_enabled: false` in the host's inventory row.
