## 1. Baseline

- [ ] 1.1 {no-behavior: measurement; its result edits proposal.md Metric} On the Mac at a load under 12 and from the dev1 ledger, time the two parts of today's `packages compile alone`: the six `mix compile --warnings-as-errors` runs and `Ops.Starter.check/1` (run `mix gatehouse.step "packages compile alone"` with the step's output timestamps, three runs). Record both with `MEASURED <date>` in `docs/agents/measurements.md` and restate the expected saving in proposal.md, Metric. Verify the rows and the restated line are there. {tokens: 15000}

## 2. One compile (`testing/FR-1363` S2)

- [ ] 2.1 Write `testing/FR-1363/S2` first in `ops/test/gates/kernel_compile_once_test.exs` over a fixture package with one warning and a fake `mix` that records each compile per package directory; red on the base, where `boundary.packages` passes the package and only `packages compile alone` fails it. Then pass `--warnings-as-errors` for the kernel packages in `Ops.Gates.Runs.boundary_packages/2` and report a warning-only failure as "<package>: does not compile alone" (design D1). Verify S2 and `ops/test/gates/runs_test.exs`. Oracle: the flag passed to every package fails a non-kernel fixture package with a warning; the old "does not compile, so its boundaries were not checked" text for a warning-only exit fails S2's message check. {tokens: 35000}

## 3. The starter beside the suites (`testing/FR-1363` S1, S3, S4)

- [ ] 3.1 After 2.1, write `testing/FR-1363/S1`, `S3` and `S4` first in `ops/test/gates/starter_beside_suites_test.exs` with the held-step harness of `beside_suites_test.exs`; red on the base, where `affected` needs `packages compile alone`. Then replace that step in `Ops.Gates` with a `starter` step (`run: Ops.Starter.check/1`, `needs: ["boundary.packages"]`, class `:reads`, in `@slotted`), drop it from `@build_writers`, and reduce `Runs.packages_compile_alone/0` accordingly (design D2, D4). Update `beside_suites_test.exs`'s writers list (Test-Rewrite: the suites no longer need the starter, which is what this change claims). Verify S1, S3, S4, `beside_suites_test.exs`, `read_only_beside_test.exs`, `static_independence_test.exs` and `mix gates.check`. Oracle: a starter step with no `needs:` starts before `boundary.packages` ends and races its `_build`; S1 checks the starter's start is after `boundary.packages` ends. {tokens: 40000}
- [ ] 3.2 {no-behavior: docs} After 3.1, replace `packages compile alone` with `starter` in `docs/agents/gates.md` and any `docs/agents/` step table. Verify `rg -n "packages compile alone" docs/agents` finds only history notes and `mix precommit` passes `doc_links`. {tokens: 5000}

## 4. Measure

- [ ] 4.1 {no-behavior: measurement} After 3.1 reaches the dev1 seat, read three prepush runs: `compile` end to `affected` start, and the `starter` step's time. Record them `MEASURED <date>` beside 1.1 and compare with proposal.md, Metric. {tokens: 10000}

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate shorten-the-writer-chain-before-the-suites --strict`. Verify each exits 0. {tokens: 10000}
