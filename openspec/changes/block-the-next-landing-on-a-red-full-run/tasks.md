## 1. Measure the full suite

- [ ] 1.1 With the orchestrator's go-ahead, run `mix gatehouse.lanes` with an empty store and every tier lane on the server with no credentials, at a clean `main`, and record in design.md Context, as `MEASURED <date>` with the host and its load: the wall time, the count of files run, the files that cannot run for lack of a credential by tier, and the files that failed. Add one line to `docs/agents/measurements.md`. Done when design.md holds all four and a failure list, if any, is attached as a task of this change. Needs a heavy run.
  {no-behavior: a measurement; no logic}

## 2. The full run (`gates/FR-010`)

- [ ] 2.1 Write `gates/FR-010/S1` to `S5` first over a local bare remote, fixture packages and fake runners, then add `Ops.FullRun` and `mix lagrange.full_run [SHA]`: a detached worktree at the head, an allowlisted environment, every file run with no store, rerun-alone classification, the note and its push. Done when `ops/test/full_run_test.exs` grades S1 to S5 green. Oracle: a run that consults the store passes S2 and fails S1; an environment built by deleting names passes S2 for `ANTHROPIC_API_KEY` and fails for a fixture `NEW_VENDOR_TOKEN`. {tier: standard}
- [ ] 2.2 Make the loop runner's tick start `mix lagrange.full_run` for the newest `origin/main` head with no note and no run in progress. Done when `packages/lagrange_loop/test/` grades the tick over a fake remote: two heads landed during a run produce one next run at the newest; and `gates/FR-010/S3` is green. {tier: standard}

## 3. The block (`gates/FR-011`, `gates/FR-012`)

- [ ] 3.1 Write `gates/FR-011/S1` to `S6` and `gates/FR-012/S1` to `S4` first over a fixture remote and queue, then add `Gatehouse.MainRed` (`status/1`, `clear/2`), `mix gatehouse.main_red [status|clear]` and the lander's call before each entry, with the two rows in `priv/refusal_fixes.tsv`. Done when `packages/gatehouse/test/gatehouse/main_red_test.exs` and `main_red_report_test.exs` grade all ten scenarios green and `mix gates.check` finds both fix rows. Oracle: a block kept in a flag file passes S1 and fails S3; a status that treats an unreadable remote as red fails S6. Needs `land-every-lane-through-one-queue` task for `mix gatehouse.land`. {tier: standard}
- [ ] 3.2 Add `--fixes HEAD` to `mix gatehouse.land enqueue` and carry it in the entry. Done when `gates/FR-011/S2` and `S4` are green against the lander's own tests, and `mix gatehouse.land status` prints a fixing entry as such.
- [ ] 3.3 Make `mix prepush` print the newest note's status and range before its first step, `red` in red, and nothing for `green`. Done when `main_red_report_test.exs` grades `gates/FR-012/S1` through the gate's output with a fixture note. {tier: standard}

## 4. The Molecule fold and the hook (`gates/FR-013`)

- [ ] 4.1 Write `gates/FR-013/S1`, `S2` and `S4` first, then make the full run include the tagged Molecule files of every `{:scenario, fallback}` tier and treat a contradicted pass as red with its pass removed from the store. Done when `ops/test/full_run_molecule_test.exs` grades S1, S2 and S4 green. Oracle: a run that reports a contradicted pass but keeps it in the store passes S1's status check and fails its store check. {tier: standard}
- [ ] 4.2 Add `docs/agents/gates.md` lines for the full run, the block, `--fixes` and the clear command. Done when `rg -n "main_red" docs/agents/gates.md` finds them and `mix docs.rules` passes. {tier: standard}
- [ ] 4.3 {person: person/001-write-patches-pre-push-patch-that.md} Write `patches/pre-push.patch` that makes a manual push to `main` call `mix gatehouse.main_red status --check` and refuse a red head with the refusal of `gates/FR-012`, and leave it for a person to apply, as `speed-up-the-dev-loop` did for its hook. Done when the patch applies cleanly to `.githooks/pre-push` in a scratch copy and a fixture push to a red fixture remote is refused. {tier: standard}
  {no-behavior: a patch for a protected path; the check it calls is task 3.1}
- [ ] 4.4 Write `testing/FR-1131/S1` and `S2` first in `ops/test/full_run_molecule_test.exs` over a fake `docker` and a fake Molecule runner that record their arguments and environment; red on `main`, where the full run reuses the image cache and skips the container drills. Then widen the full run to every `integration_docker` file and turn off every shortcut by design Decision 7. Done when S1 and S2 pass. Oracle: the recorded build calls carry `--no-cache` on the bare stage, no call names the baked tag of `testing/FR-1090`, the env holds no fact cache and the host converge's SSH settings, and the replays `slim-the-docker-tier` task 9.2 drops run. {tier: standard}
  Fault-injection: the run keeps the fact cache, and then it skips the backups drill.
  Caught-by: `ops/test/full_run_molecule_test.exs`.

## 5. Measure, then land

- [ ] 5.1 With the orchestrator's go-ahead, push a harmless commit to a fixture branch standing in for `main` on the server's remote and record `MEASURED <date>` the wall time from the push to a readable note, the load on the server, and the time a red fixture takes to be read by the lander. Done when design.md Decision 2 holds the figures. Needs a heavy run. {tier: standard}
  {no-behavior: a measurement; no logic}
- [ ] 5.2 Land the branch, then watch the first real full run on `main`. Done when a note exists for the landed head and `mix gatehouse.main_red status` prints it. {tier: standard}
  {no-behavior: a landing}

## 6. Gates

- [ ] 6.1 Run `mix precommit`, `mix openspec.check` and `openspec validate block-the-next-landing-on-a-red-full-run --strict`; verify each exits 0. {tier: standard}
  {no-behavior: gate runs; no logic}
