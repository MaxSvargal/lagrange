## 1. The weekly refresh

- [ ] 1.1 After `catch-dependency-drift-on-main-each-night` lands its `deps_drift` command, write `coding-loop/FR-604/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/deps_refresh_test.exs`, with a tmp repository, a local bare server, a lock writer stub that moves one package, and the lane gate stubbed by step outcome as the drift tests do; all three are red on the base, where the command has no refresh. Then add the `refresh` candidate of design D1 to D4 and `deps: [refresh_weekday:]` to `Lagrange.Loop.Config`. Oracle: a key by date instead of ISO week opens a second lane in S1; a refresh that runs before checking the lock's bytes opens a lane in S2. {tokens: 70000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/deps_refresh_test.exs` green, S1 to S3 red on the base.

## 2. Figures and gates

- [ ] 2.1 Before 1.1 lands, count for Lagrange, RESHER and ash_sdui the locked packages behind the newest release inside their requirement with `mix hex.outdated --all`, and record the figures under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the command are written here. {tokens: 10000} {no-behavior: a measurement} {tier: standard}
- [ ] 2.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate refresh-each-lock-within-its-requirements-weekly --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
