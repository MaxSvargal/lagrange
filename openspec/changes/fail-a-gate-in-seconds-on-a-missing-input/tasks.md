## 1. Preflight

- [x] 1.1 Write `testing/FR-1236/S1` to `S4` first in `packages/gatehouse/test/gatehouse/gate_preflight_test.exs` with fixture checkouts, a fake browser cache and a closed port; S1 is red on the base, where the gate starts its steps. Then add the preflight of design D1 to D5 as step 0, reusing the `testing/FR-1212` checks. Verify S1 to S4. Oracle: checking only that `node_modules` exists passes S1; a serial preflight without per-check timeouts exceeds 10 seconds in S3.
  - Verified: `mix test test/gatehouse/gate_preflight_test.exs` passes S1 to S4.
  - Fault-injection: the lock-against-install comparison disabled (existence of node_modules only).
  - Caught-by: `testing/FR-1236/S1` tests in `gate_preflight_test.exs` (3 of 10 fail).

## 2. Static mode check

- [x] 2.1 Write `testing/FR-1237/S1` and `S2` first in `packages/gatehouse/test/gatehouse/shebang_mode_test.exs` with a temp repository; S1 is red on the base. Then add the `shebang_mode` step of design D6 to the static tier and to the Lagrange step list. Verify S1 and S2. Oracle: reading the work tree's mode instead of the index passes S1 on a checkout where the file was `chmod`-ed but not staged.
  - Verified: `mix test test/gatehouse/shebang_mode_test.exs` passes S1 and S2; `mix gatehouse.table` finds a fix for the step.
  - Fault-injection: the mode read from the work tree instead of the index.
  - Caught-by: `testing/FR-1237/S1` "it reads the index, not the work tree" in `shebang_mode_test.exs`.

## 3. First red at once

- [x] 3.1 Write `testing/FR-1238/S1` and `S2` first in `packages/gatehouse/test/gatehouse/first_red_test.exs` with stub steps of set durations; S1 is red on the base, where findings print at the summary. Then add the step-end publish and the `affected` order of design D7. Verify S1, S2 and the keep-going tests of `gates/FR-019`. Oracle: publishing after the slowest step ends fails S1's timing.
  - Verified: `first_red_test.exs` S1 and S2 pass; `gates_test.exs`, `gates_outcome_test.exs` and `risk_order_test.exs` (keep-going and rank order) still pass.
  - Fault-injection: the step-end publish disabled, and a changed test file ranked 1 like its neighbours.
  - Caught-by: `testing/FR-1238/S1` and `testing/FR-1238/S2` in `first_red_test.exs` (both fail).

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate fail-a-gate-in-seconds-on-a-missing-input --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
  - Verified: precommit (pc5 green), ids (0 collisions), openspec.check and openspec validate --strict all exit 0.
