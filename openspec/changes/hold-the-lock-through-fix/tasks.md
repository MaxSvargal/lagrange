## 1. Fixes in the check's environments

- [ ] 1.1 Add `envs:` to `%Gatehouse.Step{}`, pass `MIX_ENV` explicitly in `Gatehouse.Steps.subprocess/2` and `Gatehouse.Gates.fixed?/3`, and make `deps.unlock` judge in `dev`, `test` and `prod` and fix by name; oracle: `packages/gatehouse/test/gatehouse/gates_fix_test.exs` `testing/FR-1389/S1` over a fixture whose path dependency has a `test`-only dependency, failing when the fix goes back to `--unused` {tier: standard}
- [ ] 1.2 Rerun the fixed steps at the end of `Gatehouse.Gates.fix/2` and raise on any still red; oracle: `testing/FR-1389/S2` with a step whose fix is `true`

## 2. Lock completeness

- [ ] 2.1 Add the `deps.locked` built-in step to `Gatehouse.Steps.defaults/1` after `deps.unlock`, scoped to `mix.lock` and `mix.exs`, and list it in `ops/lib/gates.ex`'s step inputs; oracle: `packages/gatehouse/test/gatehouse/deps_locked_test.exs` `testing/FR-1390/S1` and S2, and `steps_test.exs`'s default lists {tier: standard}

## 3. Base branch guard

- [ ] 3.1 Record an `ok` `prepush` verdict where `Gatehouse.Gates` records a `prepush` pass; oracle: a `gates_tree_pass_test.exs` case reads the row after a recorded pass
- [ ] 3.2 Add `packages/gatehouse/priv/githooks/reference-transaction` with the actor rule of `Gatehouse.Events.Context`, the verdict grep and the `origin/<base>` ancestry; oracle: `packages/gatehouse/test/gatehouse/githooks_ref_guard_test.exs` `testing/FR-1391/S1` to S3 over a temporary repository
- [ ] 3.3 Name the guard and `GATEHOUSE_REF_GUARD=off` in `mix gatehouse.githooks`'s moduledoc and `packages/gatehouse/CHANGELOG.md`; oracle: `mix gatehouse.githooks` in a fixture lists the hook {tier: standard}

## 4. Framework path in hooks and gate tasks

- [ ] 4.1 Unset an inherited `LAGRANGE_PATH` in `kit_export` (`gate-lib.sh`) and `CommitGate.kit/1` when no kit file names a directory and `mix.lock` pins `lagrange` by `git`, and print the dropped value at session start; oracle: `packages/gatehouse_openspec/test/claude_plugin_kit_path_test.exs` `testing/FR-1392/S1` and S3 {tier: standard}
- [ ] 4.2 Rerun a gate task with `LAGRANGE_PATH` unset in `Gatehouse.Gates.in_gate_env/4` under the same condition; oracle: `packages/gatehouse/test/gatehouse/gate_env_framework_path_test.exs` `testing/FR-1392/S2` with the task started as a child `mix` {tier: standard}

## 5. Merge steps

- [ ] 5.1 Add the `merge:` gate to the `.gatehouse.exs` schema and `mix gatehouse.merge REF | --continue | --check` in `packages/gatehouse`; oracle: `packages/gatehouse/test/gatehouse/merge_test.exs` `testing/FR-1393/S1` with a fixture merge step {tier: standard}
- [ ] 5.2 Run the `merge` gate over the branch's merge commits in `Gatehouse.Handback`; oracle: `handback_test.exs` `testing/FR-1393/S2` {tier: standard}

## 6. Deps match the lock

- [ ] 6.1 Run `mix deps.get` before the build in `LagrangeTestKit.Database.mix_build/3`; oracle: `packages/lagrange_test_kit/test/lagrange_test_kit/database_mix_build_test.exs` `testing/FR-1394/S1` and S2 with a `mix` stub on `PATH` that logs its calls {tier: standard}
- [ ] 6.2 Compare locked versions in `Gatehouse.Preflight`'s `deps` check and run `mix deps.get` on a difference; oracle: `gate_preflight_test.exs` `testing/FR-1395/S1` and S2 over a fixture `deps/` with `hex_metadata.config` files {tier: standard}

## 7. Advisory bumps

- [ ] 7.1 Find the smallest clearing bump in `Gatehouse.DepsAudit` by trial in a cloned scratch directory; oracle: `deps_audit_test.exs` `testing/FR-1396/S1` with the trial resolver as an override {tier: standard}
- [ ] 7.2 Add `--bump` to `mix gatehouse.deps_audit`, reusing `Gatehouse.Maintain`'s branch handling; oracle: `deps_audit_bump_test.exs` `testing/FR-1396/S2` over a temporary repository {tier: standard}
- [ ] 7.3 Add the daily `lagrange-advisories` timer and service to the `loop_host` role; oracle: `packages/lagrange_host/test/loop_host_advisory_bump_test.exs` `testing/FR-1396/S3` {tier: standard}

## 8. Gates

- [ ] 8.1 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0
