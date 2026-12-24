## 1. Prove a quiet tip on each move

- [ ] 1.1 Write `deployment/FR-2221/S1` to `S3` first in `packages/lagrange_host/test/loop_host_green_move_test.exs` with a bare mirror and a stub helper as in `loop_host_green_deadline_test.exs`, and the role render of `loop_host_green_proof_test.exs` for S3, red on the base, which has no `--quiet-for` and no move timer. Then add `--quiet-for` and `lagrange-green-seen` to `lagrange-green` (design D1) and the move timer and service to `tasks/green_full.yml` and `defaults/main.yml` (design D2). Fault-injection plan: prove a tip on first sight; S2 starts a prepush. Second: render the move timer on every host; S3 finds it on the second host. Oracle: skipping the `lagrange-green-full` check proves a red tip again in S1's variant with a `failed` line. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_green_move_test.exs test/loop_host_green_proof_test.exs` green.

## 2. A stop is no verdict

- [ ] 2.1 Write `deployment/FR-2222/S1` to `S3` first in `packages/lagrange_host/test/loop_host_green_stop_test.exs` with a stub helper that blocks on `--wait` and records `--cancel`, red on the base, which writes `failed` for S2. Then add the trap and the 130, 137 and 143 ends (design D3), the stop count (design D4) and `TimeoutStopSec` and `SuccessExitStatus=75` on both services. Fault-injection plan: count a 124 end as a stop; `loop_host_green_deadline_test.exs` sees a count file. Second: write the red marker past the bound; S3 fails. Oracle: leaving out the cancel fails S1 on the helper's record. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_green_stop_test.exs test/loop_host_green_deadline_test.exs` green.

## 3. Gates

- [ ] 3.1 Run `mix openspec.check` and `openspec validate prove-main-on-each-move --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 6000} {tier: standard}
