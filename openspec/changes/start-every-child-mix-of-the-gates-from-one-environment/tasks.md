## 1. The module

- [ ] 1.1 Create `packages/gatehouse/test/gatehouse/child_mix_test.exs` with a `# protects:` header for `gates/FR-078`, and write `S1` and `S2` first (`S1` starts `elixir -e` as the child and reads `System.get_env/0`), red while no `Gatehouse.ChildMix` exists. Then add `packages/gatehouse/lib/gatehouse/child_mix.ex` with `env/2`, `cmd/3` and `executable/1` as design D1 states, tier `:public`, and record it with `mix gatehouse.api --write gatehouse`. Verify `S1`, `S2`, an `:inherit` case and `mix gatehouse.api`. Oracle: an `env/2` that puts `extra:` before `deps:` gives `/r/deps` in `S2`. {tokens: 30000} {tier: standard}
  Fault-injection: `:own_build` leaving `MIX_EXS` set.
  Caught-by: `gates/FR-078/S1` with `MIX_EXS` in the caller's environment.

## 2. The sites

- [ ] 2.1 Write a characterization test first for `Gatehouse.CommitGate`'s child environment (no test names the module, only the hook tests reach it): in `packages/gatehouse/test/gatehouse/child_mix_sites_characterization_test.exs`, capture the env list each site of design.md Evidence builds, through each module's existing seam where it has one (`:cmd` of `Handback`, `:runner` of `AshVerify`, the `env` argument of `SuiteChecks.compile!/4`) and through a stub `mix` first on `PATH` that prints its environment where it has none. Verify the file green on the base. {tokens: 40000}
  Fault-injection: `commit_gate.ex` dropping `{"MIX_LOCKFILE", nil}`.
  Caught-by: the `CommitGate` case of `child_mix_sites_characterization_test.exs`.
- [ ] 2.2 After 1.1 and 2.1, move the `:own_build` and `:own_build_and_deps` sites: `commit_gate.ex:141`, `mutation/runner.ex:232` and `:259`, `tests/reach_replay.ex:375`, `handback.ex:230` and `open_spec/warm.ex:175`, `:216`, `:245`, each with the isolation design.md Evidence gives it and its other rows under `extra:`. Verify the characterization file, `githooks_commit_gate_record_test.exs`, `githooks_commit_gate_tree_test.exs`, `githooks_commit_gate_standing_test.exs`, `mutation_test.exs`, `tests/reach_replay_test.exs`, `handback_test.exs` and `warm_worktree_test.exs` green. Oracle: the handback moved to `:own_build` keeps the caller's `MIX_DEPS_PATH`, which its characterization case catches. {tokens: 50000}
  Fault-injection: `warm.ex` moved to `:own_build`.
  Caught-by: the `Warm` case of `child_mix_sites_characterization_test.exs`.
- [ ] 2.3 After 2.2, move the `:inherit` sites: `usage_rules.ex:17` (with `extra: [{"MIX_BUILD_PATH", nil}]`), `compile_connected.ex:32`, `tests/load.ex:118`, `tests/time_budget.ex:185`, `gates.ex:1753`, `:1791`, `steps.ex:438`, `tests/quarantine.ex:380`, `tests/suite_checks.ex:329`, `tests/repeat.ex:199`, `boundary_adopt.ex:436`, `base_refresh.ex:73`, `deps_audit.ex:44`, `:94`, `sobelow.ex:176`, `gates/overload.ex:281`, `heavy_run/pull.ex:230`, `seat.ex:229`, `open_spec/archive_ready.ex:189` and `open_spec/land/steps.ex:116`. Verify the characterization file and `usage_rules_test.exs`, `compile_connected_test.exs`, `tests/load_ceiling_admission_test.exs`, `tests/quarantine_test.exs`, `tests/repeat_pool_test.exs`, `gates_overload_test.exs`, `precommit_offload_test.exs` and the `tests/lanes_one_compile*_test.exs` files green. Oracle: `usage_rules.ex` moved to `:own_build` also unsets `MIX_BUILD_ROOT`, which its characterization case catches. {tokens: 60000}
  Fault-injection: `tests/load.ex` setting `MIX_DEPS_PATH` when the dir is the root.
  Caught-by: the `Load` root-dir case of `child_mix_sites_characterization_test.exs`.

## 3. The rule

- [ ] 3.1 After 2.3, write `gates/FR-078/S3` first in `packages/gatehouse/test/gatehouse/source_rules/project_rules_test.exs`, red while no rule exists. Then add `mix_through_one_module` beside `req_through_http` (design D2) and its `ops/seams.exs` row with the three files D2 names, each with its reason. Verify `S3`, `project_rules_test.exs` and `mix gatehouse.step source_rules` green. Oracle: a rule over `packages/gatehouse/lib` only misses `S3`'s `gatehouse_openspec` fixture. {tokens: 25000} {tier: standard}
  Fault-injection: the matcher ignoring `System.cmd/2`.
  Caught-by: `gates/FR-078/S3`'s two-argument fixture.

## 4. Gates

- [ ] 4.1 Run `mix precommit`, the `gatehouse` and `gatehouse_openspec` suites, `mix gatehouse.openspec.check` and `openspec validate start-every-child-mix-of-the-gates-from-one-environment --strict`; verify each exits 0, and once `prove-a-refactor-keeps-behaviour` has landed, `mix gatehouse.behaviour --base main` names no changed function outside `Gatehouse.ChildMix`. {no-behavior: gate runs} {tokens: 10000} {tier: standard}
