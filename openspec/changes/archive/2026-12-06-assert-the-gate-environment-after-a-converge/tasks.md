## 1. Hosts

- [x] 1.1 Write `deployment/FR-485/S1` first in `packages/lagrange_host/test/toolchain_locale_test.exs`, a local play of the toolchain's locale task against a scratch locale file; it is red on the base, which has no such task. Then add the task to `roles/toolchain/tasks/main.yml`, writing `LANG=C.UTF-8` into `lagrange_toolchain_locale_file` (`/etc/default/locale`). Oracle: appending a line instead of replacing `LANG=` leaves `LANG=C` first and fails the second converge's no-change. {tokens: 20000}
  Verify: `cd packages/lagrange_host && mix test test/toolchain_locale_test.exs --include local_play` green.
  Fault-injection: the task without `regexp`, appending its line. / Caught-by: `toolchain_locale_test.exs` (the `LANG=C` case keeps two `LANG=` lines).
- [x] 1.2 Write `deployment/FR-486/S1` to `S5` first in `packages/lagrange_host/test/loop_host_gate_env_test.exs`, a local play of `roles/loop_host/tasks/gate_env.yml` with a `lagrange-as` that runs the command as the caller, stub `mix` and `erl` that answer from scratch files, and git reading a scratch system config; red on the base, which has no such file. Then write `gate_env.yml` (one read per check, one assert over every result) and import it at the end of the role's `main.yml`, before the converged marker. Oracle: an assert that stops at the first failed check names one fault where S2 and S3 together must name two. {tokens: 50000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_gate_env_test.exs --include local_play` green.
  Fault-injection: the assert loop with `break_when: [true]`, stopping after the first check; and the read without `failed_when: false`, stopping at the failed probe. / Caught-by: `loop_host_gate_env_test.exs` (four of six red for the first, S5 red for the second).

## 2. Gates

- [x] 2.1 Run `mix compile --warnings-as-errors` in `packages/lagrange_host`, `mix openspec.check` and `openspec validate assert-the-gate-environment-after-a-converge --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
