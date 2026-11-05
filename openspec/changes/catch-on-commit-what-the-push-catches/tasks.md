## 1. Proposed contracts on commit

- [ ] 1.1 Write `verification/FR-1046/S1` and `S2` first over a fixture repository with two drafts, then add the diff-scoped `proposed_contract` step to the `Gatehouse.OpenSpec` extension's `precommit` steps, reading the changes whose proposed contract, `specs/` or `tasks.md` the diff changes; verify S1 and S2, and that `docs/agents/gates.md`'s step table lists the step with its fix; oracle: scoping by the proposed contract's path alone passes S1 when the diff changes only the draft's `specs/`, and reading every open change names two changes in S2.
- [ ] 1.2 Write `verification/FR-1046/S3` first, then add the app rule and the `test:` path rule to `Gatehouse.OpenSpec.ProposedContract`; verify S3, then run the check over this repository's open drafts and list each finding in the hand-back (the owners of those drafts fix them); oracle: accepting an app named anywhere in the change's files instead of a task line passes S3's `lagrange_nowhere` when the proposal mentions it.

## 2. One contract reader

- [ ] 2.1 Write `verification/FR-1047/S1` first, then read contracts in `Gatehouse.OpenSpec.ArchivedScenarios` through `Gatehouse.OpenSpec.Contract.parse/1`, and list with `rg -n "contract.yaml|proposed_contract" packages/*/lib ops/lib` every other reader, routing each through the parser; verify S1 and that the `rg` list holds no reader matching lines; oracle: keeping the `test:` line regex reads S1's flow-style entry as no test.

## 3. Package tests on commit

- [ ] 3.1 Write `verification/FR-1048/S1` and `S2` first over fixture packages, then make the `package_tests` step run `Ops.PackageTests.findings/3` for each check of `Ops.PackageTests.checks/0` over the diff's packages; verify S1 and S2, and that `mix precommit` on `main` passes; oracle: calling `Gatehouse.Tests.SuiteChecks.report/1` alone, as the step does now, passes S1 and names no `vocabulary` or `app_refs` finding in S2.

## 4. Wording and the stale requirement

- [x] 4.1 Write `verification/FR-1049/S1` first, then rewrite the reasons of `Gatehouse.OpenSpec.Escalation` as clauses after "it", updating the existing refusal tests to the new text; verify S1 and that the approve tests for `verification/FR-1008/S6` still pass; oracle: keeping the old "its proposed contract names" text fails S1's "it its" check.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/escalation.ex -- the app reason restored to "its proposed contract names the app #{app}"
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_test.exs -- "a widened contract's reason reads as one clause after \"it\""
- [ ] 4.2 At archive, apply the removal of `verification/FR-061`: drop its two rows from `ops/baselines/unlinked_scenarios.baseline` and run `mix gatehouse.openspec.lock --write` in the archive commit; verify `mix openspec.check` reports no `PhoenixTest.Playwright` ref and no stale baseline row; oracle: archiving without the lock rewrite fails the obligation lock check naming `verification/FR-061`.

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate catch-on-commit-what-the-push-catches --strict`.
