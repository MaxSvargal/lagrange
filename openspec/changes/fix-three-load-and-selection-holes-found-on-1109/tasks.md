## 1. The prepush play flake

- [x] 1.1 Run `mix gatehouse.flake
  packages/lagrange_host/test/loop_host_prepush_test.exs --repeat 20
  --load 2`; record failures and seeds as `MEASURED <date>`. Find the
  cause of "Could not find play.yml" at line 567 (`FR-258/S3`) and
  confirm it with a fault injection that fails in one run. Fix at the
  cause; no sleep, no wider timeout. Verify 20 of 20 under the same
  command. Oracle: a retry or a longer wait passes the loaded repeat
  and fails the injection.
  Verify: MEASURED 2026-11-12 (`docs/measurements/2026.md`, "From the holes of 2026-11-09"): `FR-258/S3` now lives at `loop_host_green_proof_test.exs:298`; 20 of 20 under `mix gatehouse.flake ... --repeat 20 --load 2` after the fix, load 6 to 127. Cause: a bare `:tmp_dir` tag is one fixed path, `tmp/<Module>/<test>`, which ExUnit empties when a test starts, so a second run of the file (a seeded `package_repeat` run since 3.7 of `name-the-load-flakes-and-fix-them-at-their-causes`, a hook's scoped run, an agent's run) deletes the first run's `play.yml` and repository. The fix gives every bare tag in `packages/*/test` and `ops/test` (154 tags in 146 files) the per-run value `Gatehouse.Tests.TmpDir.run()`, roots `LagrangeHost.LoopHostCase.once/2`'s template under the same per-run leaf, and changes the guidance that taught the bare tag (`LagrangeGen.TestHygiene`'s `instead:`, `lagrange_gen/usage-rules.md`, `LagrangeTestKit.DataCase`, `docs/agents/testing-fixtures.md`, P10 of `testing-practices.md`). Skipped: a guard rule against the bare tag (gate freeze).
  Fault-injection: packages/lagrange_host/test/loop_host_green_proof_test.exs -- the tag set back to a bare `@moduletag :tmp_dir`, two copies run side by side with seed 0
  Caught-by: packages/lagrange_host/test/loop_host_green_proof_test.exs:298 -- one copy failed in 0.2 s with "pathspec 'mix.lock' did not match any files"; with the fix three pairs passed 6 of 6

## 2. The affected selection

- [ ] 2.1 Reproduce the miss with `mix gatehouse.affected --explain`
  for a change `CredentialsTest` depends on, and write the test first:
  the selection includes `CredentialsTest`; red on `main`. Then fix
  the storage cross-package scan. Verify the test green. Oracle: a
  fix that selects every test passes the inclusion assertion and
  fails the existing narrow-selection tests of `affected_test.exs`.

## 3. The ops suites under load

- [x] 3.1 Run the `ops` suites under `--load 2`, record which tests
  time out, and find what they wait on. Fix that cause. Verify 20 of
  20 under load. Oracle: a raised `@moduletag timeout` passes the
  repeat and is refused by review as a bump.
  Verify: MEASURED 2026-11-19 (`docs/agents/measurements.md`, "From the ops tests queued on the code server"). The tests that time out are `ops/test/prompt_names_step_test.exs` and `ops/test/ops/gates_inputs_test.exs`; both wait on the VM's one code server. `Gatehouse.PromptNames.tasks/0` called `Mix.Task.load_all/0` on every run (317 task modules, 538 code-server requests, 268 modules loaded), and `Gatehouse.StepKey.codes/1` called `Code.ensure_loaded/1` on each module of the applications that judge a step only to read its compile info (326 modules of `:gatehouse` and `:lagrange_ops`, 646 requests, 323 loaded). With the code server held 100 ms per request (a tracer that suspends it, the deterministic stand-in for a loaded host), the old calls took 124.7 s and 65.9 s, `prompt_names_step_test.exs` took 57.8 s and `gates_inputs_test.exs` hit ExUnit's 60 s timeout. Both now read the beam files the code server would load, through the new `Gatehouse.CodePath` (`:beam_lib` exports and compile info), and load nothing: 4 and 3 requests, 0.47 s and 0.46 s under the same delay, results equal to the old ones on the real apps. Both files then passed 20 of 20 under `mix gatehouse.flake --repeat 20 --load 0.5` with the 100 ms delay in every run. Memoizing per VM was rejected: the code path changes inside a VM (fixtures, `Mix.Project.in_project/4`), so a memo would answer for a path that is gone. The whole `ops` suite was not repeated 20 times at `--load 2` on this shared Mac; other ops timeouts, if any, are not covered here.
  Fault-injection: packages/gatehouse/lib/gatehouse/prompt_names.ex -- tasks/0 called `Mix.Task.load_all()` first again, as before
  Caught-by: packages/gatehouse/test/gatehouse/code_path_test.exs:60 -- "tasks/0 gives the names loading every task gives, and loads no task module"
  Fault-injection: packages/gatehouse/lib/gatehouse/step_key.ex -- code/2 called `Code.ensure_loaded(module)` before reading the beam, as before
  Caught-by: packages/gatehouse/test/gatehouse/code_path_test.exs:102 -- "codes/1 keys an unloaded module by its beam as by its loaded code, and loads none"

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec {tier: standard} {tier: gate}
  validate fix-three-load-and-selection-holes-found-on-1109
  --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
