## 1. Outcomes

- [x] 1.1 Change `attempt/2` and the ledger to the four outcomes, and make the canary and report-only steps return `warned`; verify `testing/FR-923/S1`; oracle: replaying the recorded `openspec.ash.sync` failure writes `warned`, and the push still passes.
- [x] 1.2 Reproduce the stale answer on the current code, then add the product commit to the canary's hash; verify `testing/FR-923/S2`; oracle: the same test fails on the code before this task.
- [x] 1.3 Pass a full run from the canary; verify `testing/FR-923/S3`; oracle: the canary's summary lists no `unaffected` step.

## 2. Dead checks

- [x] 2.1 Fail `boundary.packages` when it cannot compile, and fail validation when the CLI is absent; verify `testing/FR-924/S1` and `S2`.
- [x] 2.2 Check gate paths and globs at load, and remove `engine_product_words.tsv`, `prose` and `studio-surface`, or restore what they meant; verify `testing/FR-924/S3`, and record each entry's fate in this change.

## 3. Remote enforcement

- [ ] 3.1 Add the workflow running `mix prepush`, and delete `.gitlab-ci.yml` once no mirror is found; verify `testing/FR-925/S1` and one green run on a pull request. A mirror that lives goes to the owner with the file left in place.
- [x] 3.2 Add `mix gatehouse.githooks --check`; verify `testing/FR-925/S2`; oracle: it flags this machine's absolute path.

## 4. Async

- [x] 4.1 Read how `directive_exactly_once_test.exs:45`, `directive_withdraw_race_test.exs:13` and `agent_run_stranded_test.exs:107` commit, add the rule, and move the two async tests to `async: false`; verify `testing/FR-926/S1` and the engine suite; oracle: the rule fails on the two tests before the fix.

## 5. Compile race

- [ ] 5.1 Try to reproduce the reported compile race with `mix prepush` on a cold `_build` three times, and record the result here. Known adjacent facts are the Mix lock keyed on the path string (e8032a23) and `boundary.packages` running `compile --force` (`ops/lib/gates.ex:337`). Verify by a recorded verdict. A reproduction opens its own change.

## 6. Found while running the gates

- [x] 6.1 Keep the canary tests clear of an inherited `LAGRANGE_CANARY=0`, which failed `affected` in a push that used the documented skip; verify `LAGRANGE_CANARY=0 mix test test/canary_test.exs`.
- [x] 6.2 Stop gate runs leaking an anonymous Postgres volume, and fail a `docker rm` without `-v`; verify `testing/FR-933/S1` and a probe of the starter's run showing no volume mount.
- [x] 6.3 Give the workflow what the suites need, `bwrap`, `pg_dump` 18 and an object store of the pin's, and correct what the second remote run found; verify the storage, model access, gatehouse, test kit and `lagrange_app` suites locally and the run named in 3.1.
