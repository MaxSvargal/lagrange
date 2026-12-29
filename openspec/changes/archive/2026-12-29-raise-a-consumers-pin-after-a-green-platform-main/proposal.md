## Why

Nothing moves a consumer's pin of Lagrange after Lagrange's `main` is
proved, and nothing says how old a pin is. Read on 2026-11-20 at Lagrange
`main` 73c149197 (`platform-wiring-analysis-1120.md`, failure 6):

- RESHER pins Lagrange `80f15b1a8` in `mix.exs` and `mix.lock`: 855
  commits behind `main` and 853 behind the dev server mirror's `green`
  (`a3afd98a1`), of which it is an ancestor. The pin was last raised by
  hand.
- Axonn pins `branch: "main"`; Reelsberry pins `11d45d79`, 2541 commits
  behind `main`.
- The host repository converges with a `deps/lagrange` checkout that has no
  lock line; it was at `8369bcc8e3`, 28 commits behind `main`.
- RESHER pins `ash_sdui` by commit too, raised by hand after a person's
  push to its mirror.

The pieces of a raise exist. `mix lagrange.upgrade REF` moves a Lagrange
pin, runs the upgraders and the product's precommit, and puts the old pin
back on a failure (`platform/FR-075`, `platform/FR-130`, `platform/FR-105`,
`platform/FR-271`, `platform/FR-272`). `deployment/FR-258` and
`deployment/FR-262` move the mirror's `green` only after a full proof of
`main`. The host train takes a branch pushed under the intake prefix
(`coding-loop/FR-599`, approved in `land-green-lanes-in-host-trains`). The
watch already restarts on a moved pin once it lands (`coding-loop/FR-319`,
`coding-loop/FR-569`). What is missing is the step between them (the watch reacts only to a landed pin,
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:73`): after
`green` moves, open a lane in each consumer that wants it, prove it with the
consumer's own gate, and hand a green lane to the consumer's landing. The
owner granted automatic dependency updates through the normal gates
(standing permission 15).

## Evidence

Read by the orchestrator on 2026-12-02 (RESHER loop on 130, last 24
hours: 23 task runs, 1 converged, 17 waiting, 91 failed loops): Lagrange
fixes reach RESHER only through a pin to a GitHub ref, and the internal
mirror's `main` (remote `dev1`) is 323 commits off GitHub `main`, so
landed fixes sit undelivered. The owner decided on 2026-12-02 that the
pin source is the internal mirror (`/srv/git`, remote `dev1`), not
GitHub: a raise reads its target there and moves the pin's URL there
(`platform/FR-317/S7`), with the consumer's own gates as the check.

Measured by the orchestrator on 2026-12-06: the RESHER pin of Lagrange
(a9b8feb4bb, raised by hand on 2026-12-04) was 1923 commits behind
Lagrange main. The fix f96ff7e63 (the blank-ask crash) had landed on main
and never reached the RESHER loop, so 7 runs could not be answered. Every
pin raise is still made by hand; `coding-loop/FR-625` starts it from the
watch.

Read on 2026-12-06 (production host 130, the owner: "I agree with all the
proposals, take them all into specs and implementation."): Axonn's pin
lagged Lagrange `main`, so its loops lacked the slot release and the stale
ask resolve that `main` already had, and held 8 of its 10 machine slots
while nothing ran. A manual bump then hit a bug in the upgrade step, which
a separate lane fixes. The watch step (task 2.1), the internal-mirror
source (task 1.4) and the products' `after_green_main` mode are what keep
the next lag from forming; this evidence moves them ahead of task 4.x.

The owner, 2026-12-12 (translated): "You must not wait for checks! Land everything ready at once! Heavy checks are
FULLY asynchronous! [...] How do we prevent such delivery situations at all? Automate it." On 2026-12-12 the loop
host ran a Lagrange pin 14 commits behind `main`; the pin raise and the host restart were made by hand. The rule
this change follows from then on: the pin follows platform `main` on every move (raise mode `after_main`), not after
a green full suite; compile is the only gate. The watch raises the consumer's pin, lands it, and the loop checkout
and services move to it at the next tick, restarting the watch; status shows the pin's lag, and a lag over one hour
alerts.

## What Changes

- **A raise lane (`platform/FR-317`).** `mix lagrange.loop raise DEP
  [--to SHA]`, run in a consumer's checkout, cuts a lane from the
  consumer's base and runs four steps: `raise` (the pin's `ref:` in
  `mix.exs` and its `mix.lock` line move together to SHA, by `mix
  lagrange.upgrade` for Lagrange and by `mix deps.update DEP` for any other
  git dependency such as `ash_sdui`), `deps.get`, `precommit`, and `hand`.
  A green lane is committed once, with a `Pin-Raise: DEP OLD..SHA` trailer,
  and handed to the consumer's train (its intake prefix on its mirror) or,
  without an intake, to its land queue. A red one is not committed or
  handed: the consumer keeps its old pin, and one inbox item keyed
  `pin-raise:DEP` names SHA, the first failing step and its last lines.
- **The watch starts it (`coding-loop/FR-625`).** For each pin whose raise
  mode in the estate is `after_green_main`, the consumer's watch reads the dependency's
  target at each tick (its mirror's `green`, or its `main` when the mirror
  has no `green`) and, when it moved past the pin, starts one raise in its
  own unit. A target whose raise went red is not raised again; the next
  one is.
- **An `after_main` pin follows main and lands on compile (`coding-loop/FR-10014`).** Its target is the
  dependency mirror's `main` on every move; the raise lane runs `raise`, `deps.get`, `compile` and `land`, pushing
  onto the consumer's base branch leased, with no precommit, train or queue before it.
- **A lagging pin alerts (`coding-loop/FR-10015`).** Each pin line says how long the pin has been behind; one
  `pin-lag:DEP` alert item is open while a non-manual pin is behind for over one hour.
- **A manual pin is reported (`coding-loop/FR-626`).** For raise mode
  `manual` nothing is started, and `mix lagrange.loop status` prints how
  many commits the pin is behind the dependency's `green`.

## Non-Goals

- The estate itself: its schema, where pins and their raise modes are
  declared, and the `pin:<consumer>/<dep>` row of `mix lagrange.platform
  check`. `declare-the-estate-and-check-every-connection` owns them; this
  change only reads a pin's raise mode.
- Landing the lane. The consumer's train or land queue does that, with the
  consumer's own prepush (`coding-loop/FR-599`, `coding-loop/FR-155`).
- A proof of a dependency that has none. A dependency whose mirror has no
  `green`, such as `ash_sdui` today, is raised to its mirror's `main`, and
  the consumer's precommit is the only proof (design D4).
- Moving the host repository's own Lagrange checkout onto a lock line. That
  is a commit in the host repository; task 4.1 asks the orchestrator for
  it, after which the host repository is one more consumer.
- Weekly refreshes and advisories inside the version requirements
  (`refresh-each-lock-within-its-requirements-weekly`,
  `catch-dependency-drift-on-main-each-night`): those move hex packages,
  this moves a git pin.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-317`. It calls `mix lagrange.upgrade`
  (`platform/FR-075`, `platform/FR-130`) unchanged.
- `coding-loop`: adds `coding-loop/FR-625` and `coding-loop/FR-626`, both
  in the watch beside `coding-loop/FR-319`.

## Impact

- lagrange_loop: `Lagrange.Loop.PinRaise` (new: the lane and its four
  steps), a `raise` command in `mix lagrange.loop`, a pin step in
  `Lagrange.Loop.Watch.tick/2`, pin lines in `status`. It reads the
  estate through `Gatehouse.Estate` of
  `declare-the-estate-and-check-every-connection`.
- lagrange_gen: `mix lagrange.upgrade` is called with `--json`; no change.
- The inbox gains items keyed `pin-raise:DEP`.
- Supersedes in part task 2.1 of the approved
  `pin-products-to-a-stable-release-tag` (design, Open Question 1).

## Consumers

- RESHER (its Lagrange pin in `mix.exs` and `mix.lock`): its watch on the
  dev server raises the pin after each `green` once the estate marks it
  `after_green_main`, and the lane joins its
  train (`packages/lagrange_loop/lib/lagrange/loop/watch.ex`).
  Cost: one precommit per `green` move in a lane on the host; a red raise
  is one inbox item to read.
  Escape hatch: raise mode `manual` in the estate stops it at once.
- RESHER's `ash_sdui` pin: the same mechanism. `ash_sdui` has no `green`,
  so the watch raises to its mirror's `main` after each person's push
  there (design D4).
  Cost: one precommit per push to the `ash_sdui` mirror.
  Escape hatch: `manual`.
- Axonn and Reelsberry: reported by `status` and the estate check; raised
  only when their estate pins say `after_green_main` and they run a watch.
  Cost: none.
  Escape hatch: `manual`.
- The host repository: once task 4.1 pins it, the same report and raise.
  Cost: one commit in the host repository.
  Escape hatch: `LAGRANGE_PATH` (`platform/FR-271`) for a local run.
