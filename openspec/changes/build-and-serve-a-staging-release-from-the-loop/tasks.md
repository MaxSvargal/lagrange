## 1. Config

- [x] 1.1 Write `coding-loop/FR-400/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/staging_test.exs`, then read and validate `staging: [release:]` in `Lagrange.Loop.Config` by design D1; verify S1, S2 and the existing config tests in that file. Fault-injection plan: validate the keys but skip the `deploy:` exclusion; S1 fails because the config is accepted. Oracle: checking only `String.starts_with?(dir, "/")` passes the absolute case of S2 and fails its `../rel` case, so S2 asserts both.
  Verify: `mix test test/lagrange/loop/staging_test.exs` in `packages/lagrange_loop`, 27 tests, 0 failures.
  Fault-injection: skipped the `deploy:` exclusion in `release_refusal/2`.
  Caught-by: `coding-loop/FR-400/S1`.

## 2. Deploy

- [x] 2.1 Write `coding-loop/FR-398/S1` and `S2` first in the same file with the injected `:cmd`, then run the `build` and `serve` steps from `Lagrange.Loop.Staging` by design D2 to D6; verify S1, S2 and the `coding-loop/FR-045` scenarios. Fault-injection plan: pass `dir` unresolved to the installer; S1 asserts the absolute worktree path and fails. Oracle: dropping `env` still passes a test that only checks the argv, so S1 asserts the env pair reaches the build call.
  Verify: same file, 27 tests, 0 failures.
  Fault-injection: passed `release[:dir]` unresolved to the installer.
  Caught-by: `coding-loop/FR-398/S1` (absolute worktree path assertion).
- [x] 2.2 Write `coding-loop/FR-399/S1` and `S2` first in the same file, then fail the deploy at the named step without a rollback by design D3. Verify S1, S2 and `coding-loop/FR-046`. Fault-injection plan: run `mix host.rollback` after a failed serve step; S2 asserts no rollback command ran and fails. Oracle: continuing to the serve step after a failed build passes S2 and fails S1, which asserts the serve command never ran.
  Verify: same file, 27 tests, 0 failures.
  Fault-injection: rolled back after a failed serve step; ran serve after a failed build.
  Caught-by: `coding-loop/FR-399/S2` and `coding-loop/FR-399/S1`.

## 3. Docs and gates

- [x] 3.1 Update the `Lagrange.Loop.Staging` and `Lagrange.Loop.Config` moduledocs and the loop section of `packages/lagrange_host/usage-rules/hosts.md` (the staging of a serving row). {no-behavior: doc text; no logic}
- [x] 3.2 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate build-and-serve-a-staging-release-from-the-loop --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 40000}
  Verify: `GATEHOUSE_LOCAL_ONLY=1 mix precommit` exit 0 on 3b252b91; `openspec validate --strict` valid; ids: 0 collisions.
