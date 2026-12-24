## 1. The nightly check (`coding-loop/FR-2172`)

- [ ] 1.1 Write `coding-loop/FR-2172/S1` to `S4` in `packages/lagrange_loop/test/lagrange/loop/openspec_check_test.exs` with a stand-in check and the lane and push stand-ins of `deps_drift_test.exs`; then add `Lagrange.Loop.OpenspecCheck` and the `openspec_check` subcommand of `mix lagrange.loop`, reading the failing steps from the check's output. {tokens: 40000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/openspec_check.ex -- open a second item each night; append a finding the draft's Evidence already names; open a lane for any failing step.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/openspec_check_test.exs -- `coding-loop/FR-2172/S2` (two items; the row named twice) and `coding-loop/FR-2172/S4` (a lane opened).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/openspec_check_test.exs` green.
- [ ] 1.2 Let the loop_host role's `lagrange-deps-drift` start `mix lagrange.loop openspec_check` after `deps_drift` for each repository, and extend `packages/lagrange_host/test/loop_host_deps_drift_test.exs` to assert it. {after: 1.1} {tokens: 10000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-deps-drift -- skip `openspec_check` when `deps_drift` failed.
  Caught-by: packages/lagrange_host/test/loop_host_deps_drift_test.exs -- the service's command list lacks `openspec_check`.
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_deps_drift_test.exs` green.

## 2. Gates and the host

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate keep-mains-openspec-check-green-each-night --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 8000} {tier: standard}
- [ ] 2.2 {needs: person} {no-behavior: a converge} After landing, converge the loop hosts' `loop_host` role. Verify the next night's journal of the dependency unit shows an `openspec_check` run per repository. {after: 1.2} {tokens: 3000} {tier: standard}
