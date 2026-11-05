## 1. Outcomes

- [x] 1.1 Change `attempt/2` and the ledger to the four outcomes, and make the canary and report-only steps return `warned`; verify `testing/FR-923/S1`; oracle: replaying the recorded `openspec.ash.sync` failure writes `warned`, and the push still passes.
- [x] 1.2 Reproduce the stale answer on the current code, then add the product commit to the canary's hash; verify `testing/FR-923/S2`; oracle: the same test fails on the code before this task.
- [x] 1.3 Pass a full run from the canary; verify `testing/FR-923/S3`; oracle: the canary's summary lists no `unaffected` step.
  Verified on the 9866e187 landing: a full run (1050 of 1050 files) whose canary summary lists no `unaffected` step.

## 2. Dead checks

- [x] 2.1 Fail `boundary.packages` when it cannot compile, and fail validation when the CLI is absent; verify `testing/FR-924/S1` and `S2`.
- [x] 2.2 Check gate paths and globs at load, and remove `engine_product_words.tsv`, `prose` and `studio-surface`, or restore what they meant; verify `testing/FR-924/S3`, and record each entry's fate in this change.

## 3. Remote enforcement

- Deferred, 3.1: the owner declined GitHub CI on 2026-11-05, so this waits on branch `lane/gates-ci`, with its spec text in `deferred.md` (D22). Add the workflow running `mix prepush`, and delete `.gitlab-ci.yml` once no mirror is found; verify `testing/FR-925/S1` and one green run on a pull request. A mirror that lives goes to the owner with the file left in place.
  Open: no run has been green. The workflow triggers on `workflow_dispatch` only and `.gitlab-ci.yml` and `ci/` stay, per D19. To finish, get `delegated_cancellation_test.exs:131` passing on the runner, get one green run, restore the `pull_request` and `push` triggers, delete the two GitLab files, and put back the assertions `remote_enforcement_test.exs` and `ci_runs_the_gates_test.exs` hold for them.
- [x] 3.2 Add `mix gatehouse.githooks --check`; verify `testing/FR-925/S2`; oracle: it flags this machine's absolute path.

## 4. Async

- [x] 4.1 Read how `directive_exactly_once_test.exs:45`, `directive_withdraw_race_test.exs:13` and `agent_run_stranded_test.exs:107` commit, add the rule, and move the two async tests to `async: false`; verify `testing/FR-926/S1` and the engine suite; oracle: the rule fails on the two tests before the fix.

## 5. Compile race

- [x] 5.1 Try to reproduce the reported compile race with `mix prepush` on a cold `_build` three times, and record the result here. Known adjacent facts are the Mix lock keyed on the path string (e8032a23) and `boundary.packages` running `compile --force` (`ops/lib/gates.ex:337`). Verify by a recorded verdict. A reproduction opens its own change.
  Verdict: reproduced on the runner, not on the laptop. Six cold runs here, on a laptop at load 4.65 to 23, never failed a compile step through a race. The first two failed `boundary.packages` on eight packages the same way each time, which was the seeded gatehouse build `2a8d64dd` removed, reproducible with one lane alone. At `e73fb6ec` all builds were cleared and each of the three runs passed `boundary.packages` and `packages compile alone`, with load 4.65, 11.48 and 7.41 at their starts. Remote run 41374868620 failed `boundary.packages` in 4.6 seconds: `could not copy recursively from .../lagrange_engine/_build/test/lib/mime` while `packages compile alone`, started the same instant, was compiling that build. `seed-from-finished-builds` is its own change.

## 6. Found while running the gates

- [x] 6.1 Keep the canary tests clear of an inherited `LAGRANGE_CANARY=0`, which failed `affected` in a push that used the documented skip; verify `LAGRANGE_CANARY=0 mix test test/canary_test.exs`.
- [x] 6.2 Stop gate runs leaking an anonymous Postgres volume, and fail a `docker rm` without `-v`; verify `testing/FR-933/S1` and a probe of the starter's run showing no volume mount.
- [x] 6.3 Give the workflow what the suites need, `bwrap`, `pg_dump` 18 and an object store of the pin's, and correct what the second remote run found; verify the storage, model access, gatehouse, test kit and `lagrange_app` suites locally and the run named in 3.1.
  The workflow's part is deferred with 3.1 and kept on `lane/gates-ci` (D22); the test corrections stay.
- [x] 6.4 Stop `engine/FR-441/S3` counting a neighbour's ports, which failed `package_repeat` in one cold run; verify the engine's test under three seeds.
- [x] 6.5 Correct the tests the third complete remote run first exercised on Linux, install `socat`, and drop a caller's `CLAUDE_CODE_BUBBLEWRAP`; verify `lagrange_model_access` passes on macOS and in the next remote run.
  The workflow's part is deferred with 3.1 and kept on `lane/gates-ci` (D22); the test corrections and the `CLAUDE_CODE_BUBBLEWRAP` drop stay.
