## 1. Tell which lock the deliveries waited on

- [ ] 1.1 On dev1, read the journal of the `lagrange-answer-*` units of 2026-11-22 for the Lagrange root and the `BuildLock` holder lines they printed, and record whether they waited on Mix's compile of the project or on a gate of the resumed turn, with the counts and the command, under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. A path `coding-loop/FR-742` does not cover becomes an SCR before 2.1. Verify: the finding and the command are written here. {tokens: 20000} {no-behavior: a measurement} {tier: standard}

## 2. Deps and build before starts

- [ ] 2.1 Write `coding-loop/FR-741/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/deps_stamp_test.exs` over a checkout built with git in a temp dir, a stubbed `:deps_get` and a stubbed start; S1 is red on the base, which fetches nothing after a follow. Then add the stamp check to `Watch.tick/2` before starts, write the stamp in `Pin` and `setup`, keep the `deps:` item and pass `--no-deps-check` while it is open. Oracle: a check that compares the lock with `HEAD~1`'s lock instead of the stamp misses a move of two commits and is caught by S1 with a two-commit follow. {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/deps_stamp_test.exs test/lagrange/loop/watch_pin_test.exs` green.
- [ ] 2.2 After 1.1 and 2.1, write `coding-loop/FR-742/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/delivery_build_test.exs` with a stubbed compile counter and a stubbed unit starter that records each command; S1 is red on the base, which starts deliveries that compile. Then compile once in the tick after a move and start deliveries without the compile. Oracle: a watch that compiles on every tick runs the compile of S2 and is caught. {tokens: 50000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/delivery_build_test.exs test/lagrange/loop/watch_deliver_test.exs` green.

## 3. The host writes the stamp

- [ ] 3.1 After 2.1, write the stamp in `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml` after a successful setup, with a role test in `packages/lagrange_host/test/loop_host_roles_test.exs` that asserts the step and its file. Verify: `cd packages/lagrange_host && mix test test/loop_host_roles_test.exs` green. {tokens: 15000} {no-behavior: a role step that writes a file the loop reads; graded by 2.1} {tier: standard}

## 4. Gates

- [ ] 4.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-the-loop-checkout-ready-before-a-command-runs --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
