## 1. The loop's verdict (`coding-loop/FR-1672`)

- [ ] 1.1 Write `coding-loop/FR-1672/S1` first in `packages/lagrange_loop/test/lagrange/loop/gate_red_step_test.exs` over the fixture `packages/lagrange_loop/test/fixtures/loop/gates/seat_output_cyrillic_rows.txt` (the change 234 log's last lines), plus the test lane, refusal, red line, self-named count and no-red-step cases; red on the base, where `Gate.named/1` does not exist and a seatless count is a harness fault. Then add the readings and `named/1` to `packages/lagrange_loop/lib/lagrange/loop/gate.ex` and call it from the rerun in `packages/lagrange_loop/lib/lagrange/loop/runner.ex`. Fault-injection plan: take every row above the count (caught by S1's `refute message =~ "dashes: clean"`); treat a bare `** (Mix)` line as a step (caught by `gate_unnamed_red_test.exs`, `coding-loop/FR-525/S4`); drop the rerun's harness fallback (caught by the no-red-step case and `gate_seat_output_test.exs`). {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_red_step_test.exs test/lagrange/loop/gate_seat_output_test.exs test/lagrange/loop/gate_unnamed_red_test.exs` green (run on 178).

## 2. The lane gate (`deployment/FR-1626`, `deployment/FR-1627`)

- [ ] 2.1 Write `deployment/FR-1626/S1` and `deployment/FR-1627/S1` first in `packages/lagrange_host/test/loop_host_lane_gate_commit_test.exs` (a mix stub that prints a gatehouse red when a flag file exists; a commit pushed two seconds after the entry started); then add `red_step`, the cleanup's red line and the mirror wait to `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`. Fault-injection plan: append the red line after the end line (caught by S1's line order through `attach` and `Gatehouse.HeavyRun.Remote`'s end-line match); fetch once (caught by FR-1627/S1); wait without a bound (caught by the refusal test's exit 2). {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_commit_test.exs --include local_play` green on a host with ansible (the test is `:local_play`).

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate name-the-failing-step-of-every-red-gate --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
