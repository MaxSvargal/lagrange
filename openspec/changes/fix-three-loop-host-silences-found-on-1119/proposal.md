## Why

On 2026-11-19 the dev server loop host (130.17.17.61) showed eight gaps
in the loop machinery. Three of them stayed silent for days: loops sat
waiting for a slot the operator had already added, the steward made no
pass from 11-16 on, and the host ran Lagrange code converged on 11-11
while `main` moved on. Nothing in the loop told anyone. The code behind
each is read on the base: `packages/lagrange_loop/lib/lagrange/loop/slot.ex`
(the wait keeps its pool),
`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward_checkout.yml`
(a missing checkout is a debug line) and
`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/main.yml:116`
(the marker is fixed text). This change makes
the slot wait follow the pool size, and gives each of the three silences
one health item in the watch, built the way `coding-loop/FR-272` builds
the stall item.

Each gap was searched for on `origin/main` at `b335cd8f8` (living specs,
`openspec/changes/` with the archive, and the open lane branches). The
table is the record for all eight; this change takes rows 1, 5 and 7, and
`fix-two-gate-holes-found-on-1119` takes rows 6 and 8.

| # | Gap (found 2026-11-19 on the dev server, as reported to this lane) | Already covered by | Where it lands |
|---|---|---|---|
| 1 | `Lagrange.Loop.Slot.wait/3` recurses with the pool it was given, so a raised `slots:` reaches no loop already waiting; a waiting loop records nothing | `size-the-warm-slot-pool-from-the-host` (approved, on `lane/lessons-1119`) sizes the pool from the host but reads it once; `free-the-slots-parked-loops-hold` (draft, `lane/free-parked-slots`) frees slots held by parked runs | here: `coding-loop/FR-589` (re-read), `coding-loop/FR-590` (item) |
| 2 | `Inbox.withdraw/2` keeps waiting runs on `{operator:}` tasks, ticked tasks and archived changes | `coding-loop/FR-504` of approved `end-and-repair-parked-runs` (task 1.2 open) covers ticked tasks and archived or gone changes | SCR `end-and-repair-parked-runs/scr/001-an-operator-task-keeps-its-parked-run.md` for the `{operator:}` case |
| 3 | the 12-loop machine limit counts every repository on the host | approved `reserve-run-units-per-product-on-a-shared-host` (`coding-loop/FR-532`, per-repository reserve), approved `size-the-warm-slot-pool-from-the-host`, `hold-run-starts-on-the-host-load` (`lane/host-admission-fix`) | nothing new: the per-repository reserve is the approved answer |
| 4 | the watch did not restart crashed RESHER loops 195, 194 and 15 | approved `restart-a-loop-that-crashed-on-the-platform` (`coding-loop/FR-325`, 4 of 5 tasks) and `give-every-failed-loop-a-retry-or-a-question` (`coding-loop/FR-570`, `FR-571`, `lane/reliability-drafts`) | nothing new; the fixes are not on the host because of row 7 |
| 5 | the steward made no pass since 11-16; its unit skips on any non-zero `ExecCondition` exit and its checkout task only prints a debug line when it cannot clone | `steward-the-loop-host-by-a-written-policy` (approved) and `run-one-steward-pass-in-shadow` (approved) say what a pass does, not that its absence is seen | here: `coding-loop/FR-591`, `deployment/FR-441` |
| 6 | `main` holds an FR-1378 and FR-1379 collision and two drafts with ticked tasks, so every lane's ids check and `openspec.check` fail | none: `testing/FR-1190` (approved `stabilize-the-loop-and-main-gate`) makes a main push read the recorded prepush pass only | `fix-two-gate-holes-found-on-1119` |
| 7 | the host's `/etc/lagrange/host-converged` dates from 11-11; the marker holds the fixed text `loop_host`, so nothing can tell how far the host lags | the steward's converge action (`coding-loop/FR-365`) is not implemented (`Lagrange.Loop.Steward.HostActions` returns an error) | here: `deployment/FR-442`, `coding-loop/FR-592` |
| 8 | the gatehouse suite reads the caller's `GATEHOUSE_BASE`: 6 of 7 in `gatehouse_run_test.exs` with it set, 7 of 7 without | none | `fix-two-gate-holes-found-on-1119` |

## What Changes

- The slot wait of `coding-loop/FR-447` reads the pool size from the host
  profile again before each try (`coding-loop/FR-589`).
- A loop that waits for a slot records `slot_waiting` and `slot_taken`
  events, and the watch opens one `slot_wait` item when a change has
  waited past `health: [slot_wait_minutes:]` (`coding-loop/FR-590`).
- Each steward pass records a `steward_pass` event, and the watch opens
  one `steward_silent` item when no pass lands in the window while the
  steward is enabled and not held (`coding-loop/FR-591`).
- The converge fails, instead of printing a debug line, when the steward
  is enabled and its checkout cannot be made, and writes the steward's
  timer period into the host profile of the account whose database it
  writes (`deployment/FR-441`).
- The converge writes the converged Lagrange commit, its source and time
  into the converged marker (`deployment/FR-442`), and the watch opens one
  `host_behind` item when the host lags its source past
  `health: [converge_hours:]` (`coding-loop/FR-592`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-watch`: adds `coding-loop/FR-589` to `FR-592`.
- `loop-host`: adds `deployment/FR-441` and `FR-442`.

## Impact

- Apps: lagrange_loop (`Lagrange.Loop.Slot`, `Lagrange.Loop.Worktree`,
  `Lagrange.Loop.Runner`, `Lagrange.Loop.Watch`, `Lagrange.Loop.Steward`,
  `Lagrange.Loop.Config`, `Lagrange.Loop.HostProfile`) and lagrange_host
  (the `loop_host` role: `tasks/steward_checkout.yml`, `tasks/main.yml`,
  `templates/host_profile.exs.j2`, and `LagrangeHost.Config`).
- No migration: the new events are rows of `Lagrange.Loop.Store.Event`
  with new `kind` values.
- Depends on `steward-the-loop-host-by-a-written-policy`, whose steward
  pass and hold this change watches.
- Deploy: one converge of the dev server after the change lands, which
  also brings the fixes of row 4 to the host.

## Metric

On the dev server, a week after the deploy (`MEASURED <date>`): no loop
waits for a slot more than 30 minutes without a `slot_wait` item; every
24 hours with the steward enabled hold at least one `steward_pass` or one
open `steward_silent` item; the marker's commit is at most
`converge_hours` behind the mirror's `main`, or a `host_behind` item is
open.
