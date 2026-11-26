## 1. The stale set (target: a lock move leaves no stale dependent in a package build)

- [ ] 1.1 Write `testing/FR-1547/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/stale_dependents_test.exs`, over a lock and a build made in a tmp dir and a stub `mix` on the lanes' PATH, as `packages/gatehouse/test/gatehouse/lanes_parallel_compile_test.exs` makes one. Start once the marking of c5ed6776e (design, evidence 8) is on main, and use it as the stale set; write no second one. Red on that base: no compile runs with `--force`. Then pass it when the marking returned a package (D3). Fault-injection plan: drop the transitive step, so a dependent of `b` keeps its stamp and S1 fails; compare versions only, so S2 fails; pass `--force` always, so S3 fails. {tokens: 30000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/stale_dependents_test.exs` green.
- [ ] 1.2 Pass `--force` after a marking in `compile_alone` of `ops/lib/gates/runs.ex`, with a test in `ops/test` that a stale package is compiled with `--force`. Fault-injection plan: leave the call out; the test fails. {tokens: 12000}
  Verify: that `ops` test file green.

## 2. Gates

- [ ] 2.1 Run `mix precommit` (Bash timeout 600000), `mix openspec.check` and `openspec validate rebuild-a-package-builds-dependents-when-the-lock-moves --strict`. Verify that each exits 0. {no-behavior: gate runs}
