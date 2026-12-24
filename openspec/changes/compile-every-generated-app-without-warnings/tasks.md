## 1. Generated applications compile clean

- [x] 1.1 Write `platform/FR-233/S3` and `S4` first in `ops/test/generated_apps_test.exs` over recorded compiler output; red with no filter. Then write `Ops.GeneratedApps` with the filter by design D2 and the generation by D1, sharing the starter's runner. Verify S3 and S4. Oracle: the set of `{file, line}` the check reports equals the generator-file warnings in the recording.
  Fault-injection: the filter keeps paths containing `lib/` anywhere, and then `deps/foo/lib/foo.ex` fails S4.
  Caught-by: `ops/test/generated_apps_test.exs`.
  Verify line: written in the no-check batch lane from the kept loop work of 9e073b0abe, with `Ops.Starter`'s runner made public over the base's newer starter; S3 and S4 run at the orchestrator's end-of-batch check.
- [ ] 1.2 Add the five fixture plans under `packages/lagrange_gen/test/fixtures/plans/` and run the check. For each warning, fix its cause in the generator (an unused helper written only when used, an alias written only when named). Verify `platform/FR-233/S1` and `S2` with the check, and the generator goldens. Oracle: the check exits 0 on all five plans. {tier: standard}
  Fault-injection: `Forms.helpers/1` writes `value/3` into a form that never calls it, and then the plan with a toggle-only update fails with an unused function warning.
  Caught-by: `ops/lib/generated_apps.ex` run by the gate step.
- [ ] 1.3 Call the check from `Ops.Gates.Runs.packages_compile_alone/0` after the starter. Measure the step with `/usr/bin/time -l` before and after, record both in `docs/agents/measurements.md` with `MEASURED <date>`, and move the call to the post-push canary if it adds more than 60 seconds. {tier: standard}
  {no-behavior: gate wiring and measurement}
- [ ] 1.4 (SCR-001) After 1.2, add the accounts plan of `platform/FR-240/S1`, whose members' page is `/`, to the five fixture plans, and run its generated `test/pages_test.exs` in the generated application against the test database. Verify it exits 0, expecting `/about` at `/about` and `/` at `/sign-in`. Oracle: a generated `@paths` whose `/` expects `/` fails that run. {tier: standard}
  {no-behavior: the generated code is unchanged; the proof runs in a whole generated application}

## 2. Gates

- [ ] 2.1 Run `mix gatehouse.openspec.id_next platform --peek` and confirm `platform/FR-233` is still this change's, renumbering spec, contract and tasks if another change took it. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate compile-every-generated-app-without-warnings --strict`. Verify each exits 0. {tier: standard}
  {no-behavior: gate runs; no logic}
