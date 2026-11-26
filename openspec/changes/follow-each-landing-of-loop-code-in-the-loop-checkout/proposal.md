## Why

Work that should run in the loops runs in hand lanes instead, because the
loops run old code. On 2026-11-26 the Lagrange loop checkout on the loop
host, `~/loops/lagrange` of dev1, was at 526adf831 of 2026-11-24 05:35
+0300, 399 commits behind the mirror's `main` (design.md, Evidence). The
orchestrator meanwhile holds 128 open plan items, 18 queued train
entries, and ran four merge waves (`mergewave2` to `mergewave5`) for loop
fixes by hand; changes have been paused since 2026-11-25.

A loop checkout moves only when a converge runs: `deployment/FR-253`
fast-forwards a clean checkout during the play, and the approved
`restart-a-loop-unit-onto-new-code` restarts the running unit when that
converge moved its code (`deployment/FR-284`). The watch's after-landing
steps run commands in the checkout when the base moves
(`packages/lagrange_loop/lib/lagrange/loop/after_landing.ex:3`), but they
do not move the checkout itself or restart a unit. A landing of loop code
therefore waits for the next converge, which is a person's or the
orchestrator's act. Lifting a pause when its condition is met is already
approved: `lift-a-hold-on-the-event-its-lift-condition-names`
(`coding-loop/FR-906`, `FR-907`); this change does not repeat it.

The owner approved the proposal on 2026-11-26 (translated: "Yes, apply
them all").

## What Changes

- **A landing of loop code moves the loop onto it (`coding-loop/FR-966`).**
  At a watch tick after a landing whose diff touches the loop's code
  paths (`loop: [code_paths:]`, default `packages/lagrange_loop/**`,
  `packages/gatehouse/**`, `packages/gatehouse_openspec/**` and
  `mix.lock`), once the checkout's followed branch (`green` for
  Lagrange) holds the landed commit and no turn runs in the loop's units,
  the watch fast-forwards the clean checkout, runs `mix lagrange.loop
  setup`'s compile step, and restarts the loop's units with `daemon-reload`
  and `restart` from a transient unit, recording one `code_follow` event.
  A dirty or diverged checkout is not moved; one item
  `code-follow:PATH` names why.
- **The status shows the lag (`coding-loop/FR-967`).** `mix lagrange.loop
  status` prints, per loop checkout, `checkout: N commits, H h behind
  BRANCH` and the commits of loop code among them; the daily metrics
  carry `checkout_lag_commits` and `checkout_lag_hours`. A lag of loop
  code older than 6 hours opens one item `checkout-lag:PATH`.

## Non-Goals

- Lifting pauses: `lift-a-hold-on-the-event-its-lift-condition-names`.
- Draining or stopping a running turn: the move waits for no turn in
  flight.
- Moving a checkout during a converge: `deployment/FR-253` and
  `deployment/FR-284` keep that.
- Moving a checkout to an unproven `main`: the followed branch is
  `green`, moved only by a proof.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-966` and `coding-loop/FR-967`.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Watch` (the follow step), a new
  `Lagrange.Loop.CodeFollow`, `Lagrange.Loop.Status` (the lag line and
  metrics), `Lagrange.Loop.Config` (`code_paths:`), through the units
  module of `run-and-read-loop-units-through-one-module`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/code_follow_test.exs`
  and `packages/lagrange_loop/test/lagrange/loop/status_checkout_lag_test.exs`
  (new).

The app touched is `lagrange_loop`. No `lagrange_host` role changes (the
role's converge path stays as `deployment/FR-284` has it) and no resource
module is touched.

## Consumers

- The orchestrator and the loop it drives (`packages/lagrange_loop/lib/lagrange/loop/watch.ex`): loop fixes reach
  the loops after their train, without
  a merge wave or a converge.
- RESHER's loop: its checkout follows its own row's branch the same way.

Cost: one watch step, one status line, two metrics, two item kinds.
Escape hatch: `loop: [code_paths: []]` turns the follow off; the converge path is unchanged.

## Metric

- `checkout_lag_commits` of loop code behind the followed branch, read
  at each tick. Baseline 399 commits and about 60 hours since the checkout head's commit on 2026-11-26
  (526adf831 of 2026-11-24 05:35 +0300). Target: 0 commits of loop code
  older than 2 hours, falsified by a day whose largest lag is over 6
  hours.
- Merge waves of loop fixes run by hand per week: baseline 4
  (`mergewave2` to `mergewave5`, 2026-11-25 and 2026-11-26). Target 0.

## Open Questions

- Follow `green` or `main`? Options: (a) `green`, proven; (b) `main`, as
  soon as it lands. Recommendation: (a); a loop on an unproven tree is how
  base reds reached loops before.
- Restart at once or at the end of the current turn? Options: (a) wait
  until no turn runs in the loop's units; (b) restart and let the turn's
  restart rule (`coding-loop/FR-004`) retry it. Recommendation: (a), a
  turn costs tokens.
