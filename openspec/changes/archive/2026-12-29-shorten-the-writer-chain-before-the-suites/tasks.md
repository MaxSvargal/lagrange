## 1. Baseline

- [x] 1.1 {no-behavior: measurement; its result edits proposal.md Metric} On the Mac at a load under 12 and from the dev1 ledger, time the two parts of today's `packages compile alone`: the six `mix compile --warnings-as-errors` runs and `Ops.Starter.check/1` (run `mix gatehouse.step "packages compile alone"` with the step's output timestamps, three runs). Record both with `MEASURED <date>` in `docs/agents/measurements.md` and restate the expected saving in proposal.md, Metric. Verify the rows and the restated line are there. {tokens: 15000} {no-behavior: moved to verify-finished-changes-on-their-hosts}
- [x] 1.2 {no-behavior: measurement; its result edits proposal.md Metric} From the dev1 prepush logs of the last 7 days (`~/loops/logs/prepush-*.log`, read only), record per Lagrange run whether `gettext` checked any package, its seconds, and the seconds from its end to the first lane's start. Record them with `MEASURED <date>` in `docs/agents/measurements.md`. Verify the row names every run the logs hold. {tokens: 10000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 2. One compile (`testing/FR-1363` S2)

- [x] 2.1 Write `testing/FR-1363/S2` first in `ops/test/gates/kernel_compile_once_test.exs` over a fixture package with one warning and a fake `mix` that records each compile per package directory; red on the base, where `boundary.packages` passes the package and only `packages compile alone` fails it. Then pass `--warnings-as-errors` for the kernel packages in `Ops.Gates.Runs.boundary_packages/2` and report a warning-only failure as "<package>: does not compile alone" (design D1). Verify S2 and `ops/test/gates/runs_test.exs`. Oracle: the flag passed to every package fails a non-kernel fixture package with a warning; the old "does not compile, so its boundaries were not checked" text for a warning-only exit fails S2's message check. {tokens: 35000}
  Verified: `cd ops && mix test test/gates/kernel_compile_once_test.exs test/gates/runs_test.exs --timeout 400000` (3 green at load 60; the gettext test of `runs_test.exs` needs more than its 60 s there). S2 is red on the base, where nothing is raised. "No other step compiled it" is S4's list check with task 3.1; the fake `mix` here records one compile per package.
  Fault-injection: ops/lib/gates/runs.ex -- the flag goes to every package
  Caught-by: ops/test/gates/kernel_compile_once_test.exs:72 -- "S2 a kernel warning fails the boundary step by name and another package passes"
  Fault-injection: ops/lib/gates/runs.ex -- a warning-only exit keeps the old "does not compile" text
  Caught-by: ops/test/gates/kernel_compile_once_test.exs:69 -- the same test

## 3. The starter beside the suites (`testing/FR-1363` S1, S3, S4)

- [x] 3.1 After 2.1, write `testing/FR-1363/S1`, `S3` and `S4` first in `ops/test/gates/starter_beside_suites_test.exs` with the held-step harness of `beside_suites_test.exs`; red on the base, where `affected` needs `packages compile alone`. Then replace that step in `Ops.Gates` with a `starter` step (`run: Ops.Starter.check/1`, `needs: ["boundary.packages"]`, class `:reads`, in `@slotted`), drop it from `@build_writers`, and reduce `Runs.packages_compile_alone/0` accordingly (design D2, D4). Update `beside_suites_test.exs`'s writers list (Test-Rewrite: the suites no longer need the starter, which is what this change claims). Verify S1, S3, S4, `beside_suites_test.exs`, `read_only_beside_test.exs`, `static_independence_test.exs` and `mix gates.check`. Oracle: a starter step with no `needs:` starts before `boundary.packages` ends and races its `_build`; S1 checks the starter's start is after `boundary.packages` ends. {tokens: 40000}
  Verified: `cd ops && mix test test/gates/{starter_beside_suites,beside_suites,static_independence,static_skip,static_passed_earlier,kernel_compile_once}_test.exs --timeout 300000` green, `read_only_beside_test.exs` green alone (run with the others at load 75 its fixed 5 s receives time out), `mix gatehouse.table` (`gates.check`'s body, run in `ops`) green. S1, S3 and S4 are red on the base.
  Differs from design D2: `needs: ["boundary.packages"]` fails `gates.check` (`testing/FR-939`: a static step needs only `compile`), so the step waits with `after:`; it then also reports when the boundary step is red. `Runs.packages_compile_alone/2` became `Runs.starter/2`. The graders of `testing/FR-1289` and `testing/FR-1306` run `boundary.packages` then `starter` where they ran the old step: every THEN holds, the old message and step names changed (Test-Rewrite). Their spec text in `spend-the-prepush-on-what-changed` still says "`packages compile alone`"; that approved text is not edited here and needs an SCR there.
  Fault-injection: ops/lib/gates.ex -- the starter step has no `after:`
  Caught-by: ops/test/gates/starter_beside_suites_test.exs:50 -- "S1 the suites start while the starter is held, which starts after the boundary step"
- [x] 3.2 {no-behavior: docs} After 3.1, replace `packages compile alone` with `starter` in `docs/agents/gates.md` and any `docs/agents/` step table. Verify `rg -n "packages compile alone" docs/agents` finds only history notes and `mix precommit` passes `doc_links`. {tokens: 5000}
  Verified: `rg -n "packages compile alone" docs/agents` finds only the three dated rows of `measurements.md`; `gates.md` holds no step table and never named the step, so no doc changed.

## 4. `gettext` per package (`testing/FR-1426`)

- [x] 4.1 After 3.1, write `testing/FR-1426/S1` to `S3` first in `ops/test/gates/gettext_per_package_test.exs` with the held-step harness of `ops/test/gates/suites_wait_test.exs` and `catalogues/2`'s `check:` option; S1 is red on the base, where the suites need `gettext`. Then add `gettext` to `@per_package_writers` and to `Runs.build_writers/1`, and mark packages in `Runs.catalogues/2` (design D5). Verify S1 to S3, `suites_wait_test.exs`, `beside_suites_test.exs`, `static_skip_test.exs`, `runs_test.exs` and `mix gates.check`. Oracle: `gettext` in `@per_package_writers` with no marks makes every lane wait for the step's end, so S1 fails; marks without the hash skip leave `a` held in S3. {tokens: 35000}
  Verified: `cd ops && mix test test/gates/{gettext_per_package,beside_suites,suites_wait,static_skip,runs}_test.exs` green (with `--timeout 500000` for the last three at load 60 to 80), `mix gatehouse.table` in `ops` green. S1 to S3 are red on the base. The fixture's lanes ask the registry itself (`BuildRegistry.await/1`) instead of starting `mix test`, which `suites_wait_test.exs` covers.
  Fault-injection: ops/lib/gates/runs.ex -- a checked package is not marked
  Caught-by: ops/test/gates/gettext_per_package_test.exs -- "S1 a lane starts once its own package's catalogues are checked"
  Fault-injection: ops/lib/gates/runs.ex -- a package skipped on its hash is not marked
  Caught-by: ops/test/gates/gettext_per_package_test.exs:126 -- "S3 a package skipped on its hash does not wait"
- [x] 4.2 {no-behavior: docs} After 4.1, add `gettext` beside `boundary.packages` as a per-package writer in `docs/agents/gates.md`. Verify `mix precommit` passes `doc_links`. {tokens: 3000}
  Verified: `mix gatehouse.step doc_links` passed on the edited `gates.md`; the whole `mix precommit` runs once at the lane's end (6.1).

## 5. Measure

- [x] 5.1 {no-behavior: measurement} After 3.1 reaches the dev1 seat, read three prepush runs: `compile` end to `affected` start, and the `starter` step's time. Record them `MEASURED <date>` beside 1.1 and compare with proposal.md, Metric. {tokens: 10000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
- [x] 5.2 {no-behavior: measurement} After 4.1 reaches the dev1 seat, read 5 prepush runs where `gettext` checks packages: its seconds and the seconds from its end to the first lane's start. Record them `MEASURED <date>` beside 1.2 and compare with proposal.md, Metric. Verify the row is there. {tokens: 8000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 6. Gates

- [x] 6.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate shorten-the-writer-chain-before-the-suites --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
