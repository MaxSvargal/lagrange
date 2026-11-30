Prepared before approval on branch `draft/scale-test-waits-by-the-host-load`: tasks 1.1 to 3.1 are done and their fault injections ran; they are ticked once the contract is approved.

## 1. The factor and the scaled options

- [x] 1.1 Add `LagrangeTestKit.Load` (`factor/0`, `scale/2`, `exunit/2`, `repo/2`, `line/1`, the kept reading) and `test/lagrange_test_kit/load_test.exs`. Verify: `cd packages/lagrange_test_kit && mix test test/lagrange_test_kit/load_test.exs`. Oracle: `testing/FR-1484/S1` to `S4` and `testing/FR-1485/S1` to `S4` pass. {tokens: 30000}
  Verify: `cd packages/lagrange_test_kit && mix test test/lagrange_test_kit/load_test.exs`: 8 tests, 0 failures on lane `lane/lggq-1124`, the code taken from `draft/scale-test-waits-by-the-host-load` and both fault injections run again here.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/load.ex -- `compute/2` without `min(@cap)`; and `refute_receive_timeout` added to the scaled ExUnit keys
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/load_test.exs:13 and :41, :60 -- FR-1484/S1 failed on 400.0 on 16 CPUs (25.0, not 8.0); FR-1485/S1 and S3 failed on the added `refute_receive_timeout`

## 2. The kit's own waits

- [x] 2.1 Pass `start/1`'s ExUnit options through `Load.exunit/1` and print the factor line over 1.0; scale the defaults of `Within.until/2`, `Owner.allow/3` and `Watchdog.default_silence_ms/0`; add `test/lagrange_test_kit/load_defaults_test.exs`. Verify: `cd packages/lagrange_test_kit && mix test`. Oracle: `testing/FR-1486/S1` and `S2` pass under `Load.keep/1` at factor 4. {tokens: 25000}
  Verify: `cd packages/lagrange_test_kit && mix test`: 171 tests, 0 failures, 3 excluded, on `lane/lggq-1124` with the code from `draft/scale-test-waits-by-the-host-load`; both fault injections run again here. The surface rows of `lagrange_test_kit.ex` wait for 3.1.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/within.ex -- the default deadline back to `Keyword.get(opts, :timeout, 1_000)`; and packages/lagrange_test_kit/lib/lagrange_test_kit/watchdog.ex -- `default_silence_ms/0` returned the unscaled base
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/load_defaults_test.exs:26 and :37 -- FR-1486/S1 failed (the wait ended at 1 000 ms, not 4 000), FR-1486/S2 failed (900 000, not 3 600 000)

## 3. Surface and gates

- [x] 3.1 Add the `Load.exunit/1` and `Load.repo/1` surface rows and README lines, the CHANGELOG entry, and `mix gatehouse.api --write`. Verify: `mix precommit`. Oracle: it exits 0. {no-behavior: surface and gate runs} {tokens: 10000}
  Verify: `mix precommit` on the staged tree: green, exit 0 (`precommit: green on base main at 8712d72ee`); `mix gatehouse.api --write` wrote the same `api.snapshot` as the draft branch.

## 4. Adoption

- [ ] 4.1 RESHER: raise the pin, pass `test/test_helper.exs`'s ExUnit options through `LagrangeTestKit.Load.exunit/1` and the test repo config through `LagrangeTestKit.Load.repo/1`, in RESHER's own change. Verify: RESHER `mix precommit`. Oracle: on a host at load per core over 1, the run prints its factor, and the staging prepush on the loaded loop host has no ExUnit or `DBConnection` timeout. {tokens: 20000}
