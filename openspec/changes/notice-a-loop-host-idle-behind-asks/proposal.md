## Why

MEASURED 2026-11-14 on the loop host: for hours the host ran at a load of
about 5 on 16 cores while every prioritized change was parked on an ask,
47 of the asks overflow asks with one cause. Nobody noticed:

- The stall item (`coding-loop/FR-272`) needs no loop to be live; a few
  loops still ran, so it never opened.
- The idle-red alarm (`coding-loop/FR-356`) needs nothing working on the
  repository; the same loops counted as work.
- The 47 asks were 47 inbox lines in a 1.5 MB inbox
  (`keep-the-inbox-to-decisions`), so the one decision that would have
  restarted most of the work was not visible as one decision.
- `mix lagrange.loop metrics` counts idle hours only from stall items, so
  the day read as busy.

The host had the capacity, the work was approved and prioritized, and one
answer was missing. The waste is the time between the host going idle
behind asks and someone answering the cause.

Metric: idle-with-parked-work minutes per day (`idle_parked_minutes` in
`metrics`), counted from the moment the condition passes its threshold;
target 0. On 2026-11-14 it would have read several hours.

## What Changes

- **The watch notices the idle host (`coding-loop/FR-431`).** Each tick it
  takes the host's use as the larger of the 5-minute load over the cores
  and the live loops over the limit. Below 0.5, with a prioritized change
  parked on an ask for 30 minutes or more, it keeps one orchestrator item:
  `host idle: K changes parked on asks, top cause ID SHAPE (M asks)`, with
  the cause's recommended answer.
- **The minutes are counted (`coding-loop/FR-432`):** `idle_parked_minutes`
  per day in `metrics`, and such a day is never `unattended`.
- **One answer per cause (`coding-loop/FR-433`):** `answer --cause ID TEXT`
  answers every waiting run of the cause item of `coding-loop/FR-423`, the
  person's runs only by the person.
- **`react` acts under a standing grant (`coding-loop/FR-434`):** an entry
  of the host's policy file for the cause's shape and answer lets `react`
  answer it, with a decision-log row; otherwise `react` sends the item to
  the host's alert channel, once and then hourly.
- **The orchestrator reads it first (`coding-loop/FR-435`):** the brief
  prints the item before everything else, and the skill's report cycle
  starts with it.

## Non-Goals

- The steward's other actions, its identity and budget
  (`steward-the-loop-host-by-a-written-policy`). This change reads the same
  policy file for one action only.
- Choosing an answer for an ask. The recommended answer is the one the ask
  group already carries; `react` answers only what the owner's grant names.
- Raising the loop's limit or starting other work while asks wait.
- Changing the stall item or the idle-red alarm; the new item covers the
  case both miss.

## Risks and decided questions

- **Q1. Which load threshold?** Decided by this draft: use below 0.5 of
  capacity, where use is the larger of load over cores and live loops over
  the limit. On 2026-11-14 the load share was 5 / 16 = 0.31. Agent turns
  wait on the model's API most of their time, so a host full of loops can
  show a low load; the live-loop share keeps such a host from counting as
  idle. At half capacity, at least half the limit's runs could start, which
  is the waste worth an item; a busier host is not where asks cost most.
  It is a setting (`idle_use`).
- **Q2. How long parked before the item?** Decided by this draft: 30
  minutes from the oldest waiting ask, the same as the stall item's default
  and three of the orchestrator's `inbox --wait 600` cycles, so an ask the
  orchestrator answers in its next cycles never raises it. A setting
  (`parked_minutes`).
- **Q3. Which changes count?** Only approved changes with `priority:` set:
  an unprioritized change is held by the owner's choice, not by an ask.
- **Q4. What `react` may answer.** Only an entry of the host's policy file
  (`coding-loop/FR-365`, D1 of the steward's change) for that exact shape
  and an answer the asks list as an option; never a person's ask. The
  policy reader is built here if this change lands first, and the steward
  reuses it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-431` to `coding-loop/FR-435`.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Health` (the `host_idle` item
  beside the stall item), `Lagrange.Loop.Limits` (the load reader),
  `Lagrange.Loop.Config` (`idle_use`, `parked_minutes`),
  `Lagrange.Loop.Status` (`idle_parked_minutes` in `health_metrics/3`),
  `Lagrange.Loop.Decide` and `Mix.Tasks.Lagrange.Loop` (`answer --cause`),
  `Lagrange.Loop.IdleRedAlarm` and a new `Lagrange.Loop.Policy` (the
  `react` action), and `Lagrange.Loop.Orchestrator` (the brief's order).
- gatehouse_openspec: the shipped orchestrator skill (`lagrange-orchestrator`),
  the report cycle's first step and the figure it reports.
