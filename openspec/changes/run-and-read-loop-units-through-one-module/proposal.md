## Why

The loop starts, reads and stops its systemd user units from five
modules, each with its own way to find `systemctl` and its own reading
of "live". Measured on `main` at `526adf831` on 2026-11-24:

- `systemctl` is looked up four ways: through `PATH` in the watch
  (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1801`) and again
  in stop (`packages/lagrange_loop/lib/lagrange/loop/stop.ex:168`),
  through `:os.find_executable` in limits
  (`packages/lagrange_loop/lib/lagrange/loop/limits.ex:67`), through
  `System.find_executable` in the host profile
  (`packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:239`), and
  through the `:systemctl` application env in gc
  (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:402`).
- Whether a loop owner lives is answered twice with two rules: the watch
  asks `show -p ActiveState` and counts `active`, `activating`,
  `reloading` and `deactivating`
  (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1667`); gc asks
  `is-active` and counts only `active`
  (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:401`). A process id is
  probed with `kill -0` in four places
  (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1664`,
  `packages/lagrange_loop/lib/lagrange/loop/gc.ex:415`,
  `packages/lagrange_loop/lib/lagrange/loop/warm.ex:495`,
  `packages/lagrange_loop/lib/lagrange/loop/mcp.ex:262`).
- The gc read of `:systemctl` is a hidden input: the one test that sets
  it does so with a global config
  (`packages/lagrange_loop/test/lagrange/loop/gc_ttl_test.exs:33`), and
  `slot_wait_test.exs` runs serial because of it
  (`packages/lagrange_loop/test/lagrange/loop/slot_wait_test.exs:6`). It
  is one of the two `env` rows of `gc.ex` in
  `packages/lagrange_loop/surface.baseline:23`.
- The unit code is about 190 of the 2054 lines of `watch.ex`
  (`systemd/3`, `alive?/2`, `active?/2`, `unit_state/3`, `in_flight/2`,
  `find/2`, `unit?/1`, `systemd_run/5`), and two approved changes add
  more of it there: `collect-ended-loop-units-and-count-only-real-failures`
  (a second `systemd-run` caller in the mix task and a collect pass) and
  the draft `hold-a-slot-by-its-live-taker-and-return-it-only-by-its-owner`
  (a sixth liveness probe, `Slot.live?/1`).

## What Changes

- A new internal module `Lagrange.Loop.Units` holds every call the loop
  makes to `systemctl`, `systemd-run`, `journalctl` and `kill -0`, each
  taking the `PATH` it searches. The watch, gc, stop, limits, the host
  profile, warm and the MCP presence call it.
- `Watch.alive?/2` stays as a one-line delegate, so `stop.ex` and every
  test keep their call.
- gc takes the `PATH` as an option (`path:`, default the process's
  `PATH`), as the watch and stop already do, and stops reading the
  `:systemctl` application env. Its rule stays its own: live when the
  state is `active`.
- Behaviour is unchanged: the same commands with the same arguments, the
  same rules per caller, the same events.

## Non-Goals

- Unifying gc's rule (`active` only) with the watch's (four states).
  The two differ for a unit that is `activating` or `deactivating`; the
  design names the case and leaves the choice to a person.
- The `:gc_removal` application env (the other `env` row of `gc.ex`).
- Lease liveness (`keep-one-live-loop-per-change`, `coding-loop/FR-301`)
  and the unit collection of `coding-loop/FR-662`; both then call
  `Lagrange.Loop.Units` instead of adding their own lookups.
- Splitting the rest of the watch (`split-the-watch-by-responsibility`).

## Impact

- `lagrange_loop`: a new `lib/lagrange/loop/units.ex`; `watch.ex`,
  `gc.ex`, `stop.ex`, `limits.ex`, `host_profile.ex`, `warm.ex` and
  `mcp.ex` call it. `surface.baseline` loses one `env` row of `gc.ex`.
- Tests: `gc_ttl_test.exs` passes its stub through `path:` in place of
  the global config; no assertion changes.
