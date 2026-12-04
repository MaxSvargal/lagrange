## 0. The marking on main (target: `Gatehouse.Tests.DepBuilds.mark_stale/2` is on main)

- [x] 0.1 Land c5ed6776e of `land/train14-1124` onto main (design, evidence 8 and 12): `Gatehouse.Tests.DepBuilds.mark_stale/2`, its calls in `compile_lane_dir`, `SuiteChecks.compile!`, `compile_package` and `compile_alone`, and `packages/gatehouse/test/gatehouse/tests/dep_builds_test.exs`. Cherry-pick it onto origin/main (merge-tree with base c5ed6776e^ is clean) and keep its test unchanged. Fault-injection plan: drop the transitive step of `mark_stale/2`; its test of a dependent of a moved package fails. {tokens: 10000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/dep_builds_test.exs` green, and `git cherry HEAD c5ed6776e c5ed6776e^` prints the commit with `-` (a cherry-pick changes its sha, so its patch, not the sha, is on the branch).
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/dep_builds.ex -- made `dependents/2` of `mark_stale/2` stop after one step.
  Caught-by: packages/gatehouse/test/gatehouse/tests/dep_builds_test.exs:33 -- "a changed lock entry marks every dependency that reads it, not the changed one"

## 1. The stale set (target: a lock move leaves no stale dependent in a package build)

- [x] 1.1 Write `testing/FR-1547/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/stale_dependents_test.exs`, over a lock and a build made in a tmp dir and a stub `mix` on the lanes' PATH, as `packages/gatehouse/test/gatehouse/lanes_parallel_compile_test.exs` makes one. Start once the marking of c5ed6776e (design, evidence 8) is on main, and use it as the stale set; write no second one. Red on that base: no compile runs with `--force`. Then pass it when the marking returned a package (D3). Fault-injection plan: drop the transitive step, so a dependent of `b` keeps its stamp and S1 fails; compare versions only, so S2 fails; pass `--force` always, so S3 fails. {tokens: 30000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/stale_dependents_test.exs` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- passed `--force` to every lane directory compile.
  Caught-by: packages/gatehouse/test/gatehouse/tests/stale_dependents_test.exs:72 -- "an unmoved lock removes nothing"
- [x] 1.2 Pass `--force` after a marking in `compile_alone` of `ops/lib/gates/runs.ex`, with a test in `ops/test` that a stale package is compiled with `--force`. Fault-injection plan: leave the call out; the test fails. {tokens: 12000}
  Verify: that `ops` test file green.
  Fault-injection: ops/lib/gates/runs.ex -- left the `--force` out of `compile_alone`.
  Caught-by: ops/test/gates/stale_compile_alone_test.exs -- "a stale package is compiled with --force after its stamp is removed"
- [x] 1.3 Call `DepBuilds.mark_stale/2` in `stale_catalogue` of `ops/lib/gates/runs.ex` before its `mix do gettext.extract`, and check that `compile_package` of `boundary.packages` calls it before its `mix compile` (0.1 brings that call). Write `testing/FR-1547/S4` first in `ops/test/gates/runs_test.exs`, over a gettext package dir as that file makes one and a build in a tmp dir with a stale `b`: red on the base, as the extract runs over the kept stamp. Add a test there that `boundary.packages` removes the stamp before its compile. Fault-injection plan: leave the `stale_catalogue` call out, so S4 fails; leave the `compile_package` call out, so the boundary test fails. {tokens: 15000}
  Verify: `cd ops && mix test test/gates/runs_test.exs` green.
  Fault-injection: ops/lib/gates/runs.ex -- left the `mark_stale` call out of `stale_catalogue` and of `compile_package`.
  Caught-by: ops/test/gates/runs_test.exs -- "the gettext extract runs after the stamp of a stale dependent is removed" and "boundary.packages removes the stamp of a stale dependent before its compile"

## 2. Gates

- [x] 2.1 Run `mix precommit` (Bash timeout 600000), `mix openspec.check` and `openspec validate rebuild-a-package-builds-dependents-when-the-lock-moves --strict`. Verify that each exits 0. {no-behavior: gate runs}
