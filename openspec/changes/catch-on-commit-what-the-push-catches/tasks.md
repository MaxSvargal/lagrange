## 1. Proposed contracts on commit

- [x] 1.1 Write `verification/FR-1046/S1` and `S2` first over a fixture repository with two drafts, then add the diff-scoped `proposed_contract` step to the `Gatehouse.OpenSpec` extension's `precommit` steps, reading the changes whose proposed contract, `specs/` or `tasks.md` the diff changes; verify S1 and S2, and that `docs/agents/gates.md`'s step table lists the step with its fix; oracle: scoping by the proposed contract's path alone passes S1 when the diff changes only the draft's `specs/`, and reading every open change names two changes in S2.
- [x] 1.2 Write `verification/FR-1046/S3` first, then add the app rule and the `test:` path rule to `Gatehouse.OpenSpec.ProposedContract`; verify S3, then run the check over this repository's open drafts and list each finding in the hand-back (the owners of those drafts fix them); oracle: accepting an app named anywhere in the change's files instead of a task line passes S3's `lagrange_nowhere` when the proposal mentions it.
  Decision (orchestrator, 2026-12-03, Q1 (b)): the `test:` path rule reads `packages/<the entry's own app>/test/...` as `test/...`; any other prefix, a foreign app's included, still fails. Cases: "a test: path under the entry's own app's packages/<app>/ passes as test/" and "a test: path under another app's packages/<app>/ fails naming the entry" in `proposed_contract_test.exs`.

## 2. One contract reader

- [x] 2.1 Write `verification/FR-1047/S1` first, then read contracts in `Gatehouse.OpenSpec.ArchivedScenarios` through `Gatehouse.OpenSpec.Contract.parse/1`, and list with `rg -n "contract.yaml|proposed_contract" packages/*/lib ops/lib` every other reader, routing each through the parser; verify S1 and that the `rg` list holds no reader matching lines; oracle: keeping the `test:` line regex reads S1's flow-style entry as no test.

## 3. Package tests on commit

- [x] 3.1 Write `verification/FR-1048/S1` and `S2` first over fixture packages, then make the `package_tests` step run `Ops.PackageTests.findings/3` for each check of `Ops.PackageTests.checks/0` over the diff's packages; verify S1 and S2, and that `mix precommit` on `main` passes; oracle: calling `Gatehouse.Tests.SuiteChecks.report/1` alone, as the step does now, passes S1 and names no `vocabulary` or `app_refs` finding in S2.

## 4. Wording and the stale requirement

- [x] 4.1 Write `verification/FR-1049/S1` first, then rewrite the reasons of `Gatehouse.OpenSpec.Escalation` as clauses after "it", updating the existing refusal tests to the new text; verify S1 and that the approve tests for `verification/FR-1008/S6` still pass; oracle: keeping the old "its proposed contract names" text fails S1's "it its" check.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/escalation.ex -- the app reason restored to "its proposed contract names the app #{app}"
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_test.exs -- "a widened contract's reason reads as one clause after \"it\""
- [ ] 4.2 At archive, apply the removal of `verification/FR-061`: drop its two rows from `ops/baselines/unlinked_scenarios.baseline` and run `mix gatehouse.openspec.lock --write` in the archive commit; verify `mix openspec.check` reports no `PhoenixTest.Playwright` ref and no stale baseline row; oracle: archiving without the lock rewrite fails the obligation lock check naming `verification/FR-061`.

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate catch-on-commit-what-the-push-catches --strict`.

## 6. The reds of 2026-11-09 on commit

- [x] 6.1 Write `verification/FR-1172/S1` and `S2` first in `packages/gatehouse/test/gatehouse/gates_diff_base_test.exs`, then make `Gatehouse.Gates.changed/0` read `Gatehouse.Base.changes/2` against the fork, and add `roles.exs`, `LagrangeHost.Playbook` and the `host.image_packages` task to the `image_packages` step's `paths:`; verify S1, S2 and the gatehouse gate tests; oracle: reading the diff against `HEAD` reports S1's step unaffected on a clean tree.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- `changed/0` restored to `Gatehouse.ChangedFiles.list("HEAD")`
  Caught-by: packages/gatehouse/test/gatehouse/gates_diff_base_test.exs -- "a committed change on a clean tree runs the step it touches"
- [x] 6.2 Write `verification/FR-1173/S1` and `S2` first in `ops/test/package_test_loads_test.exs`, then let `Ops.DiffScope` run `boundary.packages` on a package's `test/` and make `Ops.Gates.Runs.boundary_packages/2` load the test files of the packages it is given with `mix test --warnings-as-errors --dry-run`; verify S1, S2, `ops/test/boundary_packages_test.exs` and `ops/test/diff_scope_test.exs`; oracle: a step that only compiles `lib/` passes S1's `~S|a\|b|`.
  Fault-injection: ops/lib/gates/runs.ex -- `test_loads/4` returns `[]` for every `dirs`
  Caught-by: ops/test/package_test_loads_test.exs -- "a warning in a test file fails the step naming the package, and no test runs"
- [x] 6.3 Write `verification/FR-1174/S1` first in `ops/test/lane_sh_test.exs`, then put a `sh` that is dash first on the `PATH` of `Ops.Lanes`' lane environment where dash exists; verify S1 and that `packages/lagrange_host/test/host_deploy_test.exs` fails under that `PATH` with 8e17ed697 reversed; oracle: an unchanged `PATH` prints the bash version on macOS.
  Fault-injection: ops/lib/lanes.ex -- `lane_env/0` without `dash_sh/0`
  Caught-by: ops/test/lane_sh_test.exs -- "a bash-only script under the lane's sh"
