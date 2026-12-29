## 1. Name the machine cause

- [x] 1.1 Write `coding-loop/FR-2061/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/machine_check_test.exs` with a temporary slot, red on the base, which addresses every case to the person. Then add `Lagrange.Loop.MachineCheck` (design D1) and its call before a person park in `Lagrange.Loop.Runner` (design D2). Fault-injection plan: run the checks after the ask is built; S1 keeps the person addressee. Second: let a raising check fail the park; S3's raising variant hides the ask. Oracle: a check of `deps` alone fails S2. {tokens: 35000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/machine_check_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:6879 -- keep the ask's kind as it was before the check; packages/lagrange_loop/lib/lagrange/loop/machine_check.ex:56 -- a raising check fails; packages/lagrange_loop/lib/lagrange/loop/machine_check.ex:75 -- read `deps` alone
  Caught-by: packages/lagrange_loop/test/lagrange/loop/machine_check_test.exs:58 -- the kind stays `agent`; packages/lagrange_loop/test/lagrange/loop/machine_check_test.exs:111 -- the ask carries the raised error as a machine cause; packages/lagrange_loop/test/lagrange/loop/machine_check_test.exs:81 -- `:ok` for a `_build` of another account
  Note: `scr/001-the-watch-retries-a-machine-park-not-the-steward.md` records the addressee and the evidence.

## 2. Retry when green

- [x] 2.1 Write `coding-loop/FR-2062/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/steward_machine_retry_test.exs` with `Lagrange.Loop.Test.StewardCase`, red on the base, which has no such kinds. Then add the check of design D3 to the steward's `retry` and the slot rebuild before the task. Fault-injection plan: check the park's host instead of the loop's current host; S2 waits. Oracle: counting a `waiting` pass as a retry fails S1 on the retry count. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/steward_machine_retry_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/machine_check.ex:49 -- read the load of the park, not of the host now; packages/lagrange_loop/lib/lagrange/loop/machine_parks.ex:196 -- retry without the check
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_machine_retry_test.exs:72 -- the change still waits on a calm host; packages/lagrange_loop/test/lagrange/loop/steward_machine_retry_test.exs:51 -- a pass on a full disk starts the change and counts a try
  Note: `Lagrange.Loop.MachineParks` retries, as `scr/001-the-watch-retries-a-machine-park-not-the-steward.md` says; `Lagrange.Loop.Test.StewardCase` is not used.

## 3. Gates

- [x] 3.1 Run `mix openspec.check` and `openspec validate address-machine-causes-to-the-steward --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 6000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
