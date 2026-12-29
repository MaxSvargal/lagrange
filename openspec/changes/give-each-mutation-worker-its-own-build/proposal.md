## Why

`mix gatehouse.mutate` runs its mutants side by side (`jobs`, default half the schedulers, `packages/gatehouse/lib/gatehouse/mutation/runner.ex:65`), and every worker's `mix test` writes the same `_build`: `base_env/4` unsets `MIX_BUILD_PATH` and `MIX_BUILD_ROOT` (`packages/gatehouse/lib/gatehouse/mutation/runner.ex:238`), so each child builds into the app's one build folder. Any exit other than 0 and the invalid-mutant status counts as `killed` (`packages/gatehouse/lib/gatehouse/mutation/runner.ex:174`). A protocol consolidation race or a test that times out under the load of the other workers is therefore scored as a kill, and the kill numbers of a parallel run are not the suite's strength. Nobody can select the kit's derived suites either: the runner passes test files from the closure, and the derived suites are mounted by tag, so the 2026-12-01 verification measured them with a hand script.

## Evidence

- kit-verify3-1201 (report `~/.claude/orchestrator/kit-verify3-1201.md`, finding 1, MEASURED 2026-12-01 on the owner's Mac, `5bf3d16cfc`): two identical 6-job runs of the same 20 `lagrange_model_access` mutants disagreed on 7 of 20. Kept outputs show `File.Error ... could not write to file .../_build/test/lib/lagrange_model_access/consolidated/Elixir.SBoM.CycloneDX.JSON.Encodable.beam: no such file or directory` and timing tests failing under load (`CliInterruptTest` "the child never opened its tool call", `HaltedTurnTest` "the forced end took 12937 ms"), all scored as kills. With 3 jobs, 12 of 20 runs hit the race.
- Same report, serial (`JOBS=1`): the model_access sample drops from 8 / 13 / 14 (derived / hand / union, round 2, 6 jobs) to 8 / 8 / 9; the 8 billing mutants round 2 scored as derived kills survive the derived suite serially under three seeds. Round 2's "derived adds 19 billing kills" was mostly race noise.
- Same report, method notes: the derived and hand sets were selected by a hand script (`--only derived`, `--exclude derived`), since `gatehouse.mutate` has no tag selection (round-2 finding 5, still open).
- The script shares `Gatehouse.Mutation.Runner.mix_test/6` and the same unset build path with `gatehouse.mutate` (`packages/gatehouse/lib/gatehouse/mutation/runner.ex:258`).

## What Changes

- **One build folder per worker (`verification/FR-9118`).** With more than one job, each worker runs its `mix test` children with its own `MIX_BUILD_PATH`, seeded once per run from the app's warm test build by hard links, so no two concurrent children write one folder. One job keeps today's shared build.
- **Infrastructure failures are not kills (`verification/FR-9119`).** A run that exits non-zero without a failed test (the catch file is empty) ends `infra` with its log tail, is re-run once alone, and keeps `infra` only if the re-run fails the same way. A kill seen under more than one job is confirmed by re-running the catching test file alone; a kill that does not repeat ends `flaky`. The summary counts `infra` and `flaky` apart and never as killed. Each kill also names what made it, an assertion, a raise or a failed `setup_all`, and the summary and report count the three apart (SCR-001): only the first shows that a test checks the behaviour.
- **Select tests by tag (`verification/FR-9120`).** `--tests-tag TAG` (repeatable) and `--exclude-tag TAG` pass `--only` and `--exclude` to every child, so `--tests-tag derived` mutates against the mounted derived suites without a hand script, and `--exclude-tag derived` against the hand tests alone.

## Non-Goals

- Changing the operators, the scope, the cache or the weekly run of `run-mutation-testing-on-demand-and-weekly`.
- A mutation score target or any gate on mutation results (`verification/FR-020`).
- A new score. `verification/FR-027` keeps its formula; a raise and a failed setup stay kills.

## Impact

`packages/gatehouse`: `Gatehouse.Mutation.Runner` (worker builds, `infra` and `flaky` outcomes, tag flags to the child), `Gatehouse.Mutation.Mutant` (two outcomes), `Gatehouse.Mutation.Catch` (what made the kill), `Gatehouse.Mutation.CLI` (`--tests-tag`, `--exclude-tag`), `Gatehouse.Mutation.Report` (the two counts, and the three kinds of kill). No resource changes.

## Consumers

- RESHER and Lagrange agents who run `mix gatehouse.mutate --jobs N` in a task (`packages/gatehouse/lib/mix/tasks/gatehouse.mutate.ex`): the kill count they read is the suite's, not the host's load.
  Cost: one hard-linked copy of the app's test build per worker per run (seconds, no compile); one alone re-run per `infra` run and per kill seen under several jobs.
  Escape hatch: `--jobs 1` runs serially on the shared build as today.
- The kit verification lanes (`kit-verify*`): `--tests-tag derived` and `--exclude-tag derived` replace the hand mutation script.
  Cost: none.
  Escape hatch: not needed.

## Overlap checked

- `run-mutation-testing-on-demand-and-weekly` (approved, not archived) owns `gatehouse.mutate`: its `partition_suffix:` and `jobs:` settings (`verification/FR-1259`) give the database a partition, not the build; its `--tests` (`verification/FR-1273`) names test files, not tags; nothing in it scores a non-assertion failure. This change builds on its `jobs:` and is ordered after its tasks 1.2 and 8.1 when both are open.
- `seed-scratch-mix-builds-from-a-dependency-build-per-lock` (approved) seeds scratch builds from the checkout's build in `ops`; the worker seed here is the same idea inside `gatehouse`, which cannot depend on `ops`.
- No open draft names mutation or a per-worker build (checked 2026-12-02 over every `status: draft` change).
