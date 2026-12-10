## Why

The owner's goal (2026-11-29, translated) is 100 closed RESHER product tasks a day, then 200. On 2026-11-29 RESHER main had 10 task checkboxes closed in 24 h, and the RESHER loop closed 1 task in its last 26 active hours. Over the same window (2026-11-28 05:30Z to 2026-11-29 07:30Z, read on 130 from the loop database) the pool of 20 `dev2` turn slots ran 4.6 turns at once on average, 0.8 of them RESHER's. Lagrange's own loop took 83% of the turn-hours (97 h against 20 h) and 68% of the week's tokens. See design.md, Evidence.

Two rules keep turns from running:

- **The load wait.** A new turn waits while the one-minute load is over `load_per_core` times the cores, unless no turn runs at all (`packages/lagrange_loop/lib/lagrange/loop/load_admission.ex:36`, called from `packages/lagrange_loop/lib/lagrange/loop/accounts.ex:248`). The owner runs 130 at 90 to 100% load by design (2026-11-28), with tests and gates sent to 178. So the bound (40 on 16 cores) was over for 23.2 of the 26 hours. New turns started only in herds, at the moments no turn ran, and a run waited 40 min (Lagrange) or 110 min (RESHER) on average from its task start to its turn. 357 of the 403 idle slot-hours fell inside the hold.
- **No order between products and the platform.** The watch shares the machine's limit equally between the repositories of one loop database (`coding-loop/FR-522`, `packages/lagrange_loop/lib/lagrange/loop/limits.ex:196`, `packages/lagrange_loop/lib/lagrange/loop/watch.ex:583`). It does not let a product's backlog go first. Under one quota-limited account (dev1 is held to 2026-12-03, dev2 had used 85% of its week), every platform turn spends tokens a product task needs.

## What Changes

- **No turn waits on the load (`coding-loop/FR-1917`).** The runner and the reviewer stop passing `load_per_core` to `Lagrange.Loop.Accounts.turn/3` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2475`, `packages/lagrange_loop/lib/lagrange/loop/turn/review.ex:159`). A turn waits only for an account and a turn slot. `load_per_core` stays the default route floor (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:202`).
- **Products first, by one ordered list (`coding-loop/FR-1918`).** A host profile key `order` lists repository names (`packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:522`). While a repository listed earlier waits for a slot, a later one starts no loop and no plan (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:491`, `Lagrange.Loop.Limits.order/3` at `packages/lagrange_loop/lib/lagrange/loop/limits.ex:171`). An earlier repository never leaves its slot to a later one. There are no weights.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1917` and `coding-loop/FR-1918` (added). FR-1917 retires the turn bound of `coding-loop/FR-412`, `coding-loop/FR-413` and `coding-loop/FR-605` for the loop. FR-1918 refines `coding-loop/FR-522`.

## Supersedes

No open draft on main covers either rule. This change overlaps the approved, unbuilt `keep-each-seat-full-of-coding-sessions`: its `lanes_min` floor under load (`coding-loop/FR-561`) has no load wait left to react to. A person should drop that part when they next revise it. `settle-the-bundle-route-follow-ups` (draft) renders `route_floor` in the profile template. Once it lands, `load_per_core` can go entirely.

## Non-Goals

- Several tasks of one change at once. RESHER had 32 ready approved changes with 233 open tasks against 20 turn slots (design.md, Evidence), so the turns can fill one task per change. What keeps those changes from running is asks, the dirty-slot refusal and the load wait, not their number.
- Deleting `Lagrange.Loop.LoadAdmission` and its three test files. Removing a test needs a person (`test_integrity`), so tasks.md lists it as a person task.
- The dirty RESHER slots (663 failed answer deliveries and 9 failed starts on `?? packages/`). Main fixed this in `b3ec84606`, but the RESHER pin `c03a645e9` predates it. Raising the pin is an orchestrator step (design.md, Settings).

## Metric

- Hours with the `load:` hold standing, out of 26 active hours: 23.2 on 2026-11-29. Target 0.
- RESHER share of turn-hours on the shared pool while RESHER has a change waiting on the limit: 17% on 2026-11-29. Target 100% of what starts.
- RESHER closed tasks a day: 10 on main (1 by the loop). Target 100.

## Impact

- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, `reviewer.ex`, `watch.ex`, `limits.ex`, `host_profile.ex`, `config.ex`.
- `lagrange_host`: the `loop_host` role renders the owner row's `order` (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/host_profile.exs.j2:25`).
- Tests: `packages/lagrange_loop/test/lagrange/loop/turn_load_test.exs`, `packages/lagrange_loop/test/lagrange/loop/watch_order_test.exs` and `packages/lagrange_host/test/loop_host_profile_render_test.exs`.
