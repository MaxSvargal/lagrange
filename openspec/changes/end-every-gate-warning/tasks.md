## 1. The freeze

- [ ] 1.1 Write `verification/FR-1175/S1` to `S5` first in `ops/test/gates/gate_freeze_test.exs` (`@moduletag closure: :tree`) over a fixture git repository whose base and head each hold a `gate_steps.tsv`, a step list and an `openspec/changes/` tree; red on `main`, where no guard exists. Then write `ops/baselines/gate_steps.tsv` from `Ops.Gates.list/1` and the guard of design D1, and add it to `gates.check`. Verify S1 to S5 and `mix gatehouse.step tree_guards` on this tree. Oracle: S1's failure text names `c` and `gate_incident:`; a guard that compares counts per gate instead of the union passes a step moved from `prepush` to `precommit` as an addition and fails S3's sibling case.
  Fault-injection: the guard counts added rows only, ignoring removed ones, and then it accepts a cited log path without checking the file exists.
  Caught-by: `ops/test/gates/gate_freeze_test.exs`.
  Written (no-check lane, nothing run): `Ops.GateFreeze` (`ops/lib/gate_freeze.ex`), `mix ops.gate_freeze` (`--write` writes the step list from `Ops.Gates.list/1`), `gates.check` runs it after `gatehouse.table`, and `ops/test/gates/gate_freeze_test.exs` grades S1 to S5 and the tree. Step names are compared across gates, so a step moved between gates is no addition. A base without `gate_steps.tsv` (the commit that lands it) has nothing to compare.
  Left: `ops/baselines/gate_steps.tsv` is not written; compiling `ops` here took over two minutes. Run `mix ops.gate_freeze --write` once, then the tests.
- [x] 1.2 Add `gate_incident:` to `Gatehouse.OpenSpec.Metadata` (a list of `step:` and `log:` maps) with a test in `packages/gatehouse_openspec/test/gatehouse/open_spec/metadata_test.exs` that a malformed entry is reported with its change and key. Verify the test and `mix openspec.check`. Oracle: a `.openspec.yaml` holding `gate_incident: [{step: c}]` is reported as missing `log:`; a reader that drops unknown keys passes it silently.
  Fault-injection: the reader accepts an entry without `log:`.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/metadata_test.exs`.
  Written: `Metadata.gate_incidents/2`. A malformed entry reaches `openspec.check` through the freeze guard of 1.1 (`gates.check`), so no check step is added during the freeze. Not run (no-check lane): the test and `mix openspec.check`.

## 2. An owner and an end for each warning

- [x] 2.1 Write `verification/FR-1176/S1` to `S5` first in `packages/gatehouse/test/gatehouse/step_warns_test.exs` over a fixture project of stub steps and an injected date; red on `main`. Then add `warns:` to `Gatehouse.Step`, its end in `Gatehouse.Gates` for the push and process gates by design D4, and the field in `mix gatehouse.brief --gates`. Verify S1 to S5, the existing `Gatehouse.Gates` tests, and `testing/FR-059/S1` to `S5` and `testing/FR-085/S1` and `S2` as modified by design D6. Oracle: S2's run exits non-zero and S4's exits zero over the same steps; an end applied in every gate fails S4.
  Fault-injection: the date comparison uses `<` against the run date, so the last day fails, and then the end runs in `precommit` too.
  Caught-by: `packages/gatehouse/test/gatehouse/step_warns_test.exs`.
  Written: `Gatehouse.Warns` judges each result as it lands in `Gates.run/2` (`warns:` option); `run_recorded` passes it for `prepush` and `openspec_check`, `mix openspec.check` for its run; `Gatehouse.Table.warns/1` adds the table to `mix gatehouse.brief --gates`. A cached or earlier warning ends too. Not run (no-check lane): the new test, the `Gatehouse.Gates` tests, `testing/FR-059` and `testing/FR-085`.
- [x] 2.2 Give each step of design D3 that warns today its `warns:` in `ops/lib/gates.ex`, dated by its verdict: B rows the owner change's end, A and C rows 2026-12-07. {no-behavior: configuration of the field 2.1 adds} Verify `mix gatehouse.brief --gates` lists a change and a date for every row of D3 and `mix prepush` stays green on this tree.
  Written: `@warns` in `Ops.Gates`, set by `steps/1`. A and C rows end 2026-12-07 under the change D3's owner column names, else this change. No owner change records an end date, so the B rows (`prompt_names`, `rule_tests`, `spec bytes`) take 2026-12-31; moving one is a one-line edit. Not run (no-check lane): `mix gatehouse.brief --gates` and `mix prepush`.
  Decided 2026-12-03 by the orchestrator (standing permission 13): the B rows keep 2026-12-31, and their end dates move into the owner changes' metadata later; the A and C rows keep 2026-12-07, and 3.2, 3.4 and 3.5 land before 2.1 and 2.2 reach `main`.

## 3. Paid now (verdict A)

- [x] 3.1 Add `Removed after 2026-12-07.` to the three `@deprecated` attributes of `Lagrange.Hosting.Publish.MigrationClassifier`, and file the alias move in Axonn's intake. {no-behavior: deprecation text} Verify `mix gatehouse.step deprecations` ends `ok`.
  Written: the three dates. Left: the alias move in Axonn's intake is outside this repository. Not run (no-check lane): `mix gatehouse.step deprecations`.
- [ ] 3.2 Pay the 31 test-hygiene hits of design D3 in `packages/gatehouse`, `lagrange_billing`, `lagrange_host`, `lagrange_loop`, `lagrange_model_access` and `lagrange_storage`, each by its row's replacement in `docs/agents/testing.md`, and write a `test.ceiling` at the remaining count where a package has none. {no-behavior: test-only edits} Verify each package's suite and `mix gatehouse.step source_rules` with no `hygiene_ceiling` line.
  Left (no-check lane, 2026-12-03): the hits are what the `source_rules` scanner counts, not what a text search finds (a search matches calls inside script strings and permitted seams), and a run of the scanner over the existing build timed out at 110 s. Needs a lane that may build: list the hits with the scanner, then edit each and run its suite.
- [x] 3.3 Cut or record the 17 compile-connected edges over `ops/baselines/compile_connected.tsv` (engine 10, loop 6, host 1): cut an edge whose call can go through a runtime seam; record one that cannot with its owner and end. {no-behavior: dependency shape} Verify `mix gatehouse.step layers` ends `ok`.
  Engine: the ten edges are `pay-down-the-ratchet-rows` 3.3 (six `-> RoleOptions` cut, four DSL edges recorded). Host: `LoopProbe` joins `LagrangeHost.priv/0` at run time, which cuts its edge to `lagrange_host.ex`. Loop: measured ten now, each `store.ex -> store/*.ex` of the domain's `resources` section, recorded `forced: resources`. Measured with `mix xref graph --label compile-connected --no-compile` over today's build; not run (no-check lane): `mix gatehouse.step layers`.
- [ ] 3.4 Settle the 92 `package_surface` rows not in `surface.baseline` (67 dead, 21 test-only, 4 data): delete dead code, move test-only helpers under `test/support`, list the data rows. Verify each touched package's suite and `mix gatehouse.step package_surface` reports no row outside the baseline. Oracle: the dead-code deletions leave `mix compile --warnings-as-errors` green in every dependent package; a deletion of a function another package calls by `apply/3` fails that package's suite.
  Fault-injection: a "dead" function still reached through `apply/3` is deleted.
  Caught-by: the dependent package's suite.
  Left (no-check lane, 2026-12-03): the 92 rows come from `package_surface`, which needs the build, and a deletion is safe only with the dependent suites run (the fault above). Needs a lane that may build and run tests.
- [ ] 3.5 Run `mix gatehouse.needs_person --migrate --write` (task 5.2 of `queue-every-persons-decision-in-one-place`, if it has not run) and write the 14 missing person files. {no-behavior: change metadata} Verify `mix openspec.check` shows no `person files` line.
  Left (no-check lane, 2026-12-03): the migrate run is a mix task over the build, and the build takes over two minutes here; the 14 files are the ones that run names. Needs a lane that may build.
- [ ] 3.6 Queue the decision of `keep-a-no-op-compile-from-rewriting-the-build/scr/001` for the owner through `mix gatehouse.needs_person` (`queue-every-persons-decision-in-one-place`, design D7). {person: person/001-decide-the-no-op-compile-scr.md} Verify `mix openspec.check` shows no `scr status` line.

## 4. Made errors (verdict B)

- [ ] 4.1 Make `prompt_names` blocking once task 1.2 of `make-the-principles-template-product-neutral` lands, with the `accounts_exist.yml` message reworded to name the role step, not `mix host.person`, until `add-a-person-to-the-host` 1.1 ships the task; the owner's allow entry for `mix host.person` is queued through `mix gatehouse.needs_person` (design D7). {person: person/002-allow-mix-host-person-until-it-ships.md} Verify a fixture prompt naming an unknown task fails `mix gatehouse.step prompt_names`. Oracle: the step's result is `failed` for the fixture and `ok` on this tree; a step left in report mode returns `warned`.
  Fault-injection: the step keeps returning `{:warned, text}`.
  Caught-by: `packages/gatehouse/test/mix/tasks/gatehouse_prompt_names_test.exs`.
- [ ] 4.2 Triage the ten files of design D9 by its rule and record the outcome per file in D9. Where the detector is wrong, write the test first in `packages/gatehouse/test/gatehouse/tests/rule_tests_test.exs` under `@tag subject: "testing/FR-085"`: a test file that parses fixtures it lists with `Path.wildcard/1` under its own `test/fixtures` directory is not counted, and one that wildcards `lib/` still is; red on `main`. Then narrow the detector, add a baseline row only for a file D9 marks recorded by a person, and set `blocking?: true` on `Gatehouse.Tests.RuleTests` for a file not in `ops/baselines/rule_tests.tsv`. Verify a fixture file outside the baseline fails `mix gatehouse.step rule_tests`. Oracle: as 4.1.
  Fault-injection: the baseline is read as a prefix match, so a new file under a listed directory passes.
  Caught-by: `packages/gatehouse/test/gatehouse/tests/rule_tests_test.exs`.
- [ ] 4.3 Make `spec bytes` an error once `split-the-testing-capability` lands. Verify a fixture spec over its row fails `mix openspec.check`. Oracle: the check's exit is non-zero for the fixture and zero on this tree.
  Fault-injection: the check compares against the old row.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/spec_bytes_test.exs`.
- [ ] 4.4 After 3.4, make a `package_surface` row not in `surface.baseline` fail the step. Verify a fixture module with a new dead function fails it. Oracle: as 4.1.
  Fault-injection: the step keeps reporting new rows.
  Caught-by: `packages/gatehouse/test/gatehouse/package_surface_test.exs`.

## 5. Deleted (verdict C)

- [ ] 5.1 Needs the owner's yes first: removing a check is the owner's call under the standing permissions (design D8), so no code changes until the person file records the answer; on a no, this task becomes verdict B with an owner change and an end. On a yes, delete the computed-keys report of `Gatehouse.Registries` (`computed/2` and its use in `check/1`), with its tests. {person: person/003-delete-the-registries-computed-keys-report.md} {no-behavior: a report line no gate acts on} Verify `mix gatehouse.step registries` ends `ok` and the `registries` tests pass.
- [ ] 5.2 Delete the "no other package names it" class of `package_surface`, with its tests, or confirm `declare-the-public-surface-in-one-place` dropped it. {no-behavior: a report line no gate acts on} Verify `mix gatehouse.step package_surface` ends `ok`.
  Left (2026-12-03): the class is `own-package`, which `declare-the-public-surface-in-one-place` task 2.2 drops along with every `surface.baseline` rewrite; that task is still open (the change is in progress), so deleting it here would collide with its lane. Confirm after that change lands.

## 6. The freeze ends

- [ ] 6.1 On `main` after every task above, run `mix gatehouse.run precommit --all --json`, `mix prepush` and `mix openspec.check`, and save their step lines as `evidence/freeze-end.txt`. {no-behavior: the freeze-end check} Verify no line ends `warned`. Archiving this change then removes its directory, which is what ends the freeze of `verification/FR-1175`.
- [ ] 6.2 Run `openspec validate end-every-gate-warning --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.id_next verification --peek`. {no-behavior: id bookkeeping} Verify all three are green and no id of this change collides.
