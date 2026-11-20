## Context

`Gatehouse.Tests.TimeBudget.judge/2` reads the durations store, then the
diff's selection, then splits the files over budget into those it may
rerun and those it only reports. The rerun happens only at a hand-back
(`refuses?`); outside it every file over budget is reported. The selection
is computed eagerly with `Keyword.get_lazy/3`, so it runs in every
precommit.

`testing/FR-1229/S3` runs 20 times in four `async: true` modules of five
(`testing/FR-1338`). `Ops.Tiers.entries/0` (`ops/tiers.exs`) declares
tiers: `:integration_docker` and `:local_play` run in `mix test.tiers` and
the nightly proof, and `mix test.affected` and `prepush` hold them back.

The loop host tests use `LagrangeHost.LoopHostCase`: one converge per
module (`setup_all` with `once`), and `copy/1` gives each test a fresh
`cp -Rp` of the template. Tests call the real `lagrange-prepush` helper
with `LAGRANGE_PREPUSH_POLL=0.1`; the release helper sleeps
`LAGRANGE_EDGE_SETTLE` (2 s by default,
`packages/lagrange_host/priv/bin/release.sh:70`).

## Evidence

MEASURED 2026-11-20, read only, sources of the proposal:

| what | where | figure |
|---|---|---|
| `time_budget` | Mac `events.jsonl`, `gate_step` since 2026-11-18 | 261 runs, 9.27 h, median 28.6 s, 257 warned, 0 failed |
| race check modules | Mac durations store | 82, 67, 75, 52 s |
| `loop_host_prepush_test.exs` | Mac durations store; dev1 | 1051 s, 51 tests, 39 over 10 s; 283 s |
| `loop_host_checkouts_test.exs` | Mac durations store; dev1 | 823 s, 37 tests, 33 over 10 s; 226 s |
| whole store | Mac durations store | 466 of 10924 tests over 5 s take 6209 of 10757 s |

The share of `time_budget`'s 28.6 s that the selection takes is not
measured; task 1.1 measures it before task 2.1 changes code.

## Goals / Non-Goals

**Goals:** a report-only step costs only its report; a race proven gone
is repeated where a miss costs a night, not a push; the loop host tests
keep every assertion at a lower cost.

**Non-Goals:** those of the proposal.

## Decisions

**D1. The selection is a function, called only at a hand-back.** `judge/2`
takes `select:` (a zero-arity function, defaulting to the diff's selection)
in place of the eager list, and calls it only when `refuses?`. `selected:`
stays as a list for existing callers and wins over `select:`. The step's
report outside a hand-back keeps its words. Alternative: drop the step from
precommit. Rejected: where it runs belongs to `testing/FR-1051` and
`testing/FR-1062` (approved), and the report itself is the warning the
loop reads.

**D2. Measure before cutting.** If task 1.1 shows the selection is under
half the step's time, task 2.1 still lands (it removes a needless diff
read), and design.md names the larger part for a follow-up. Recommendation
taken: measure with `:timer.tc/1` around the three parts on the Mac over
10 precommits.

**D3. Runs 6 to 20 move to a `:repeat` tier (SCR-001).** A new entry in
`Ops.Tiers.entries/0`: `tag: :repeat`, `runs_in: "`mix test.tiers` and the
loop host's nightly proof; `mix test.affected` and `prepush` hold it
back"`, a gate lane in `packages/gatehouse`, inputs `:all`. The modules
`lanes_one_compile_runs_2_test.exs` to `_4_test.exs` get `@moduletag
:repeat`. Module 1 is unchanged. Recommendation taken: 5 runs in the gate
(SCR-001, alternatives).

**D4. Loop host levers in order, each kept only if it holds every
assertion.**
1. The helper's waits come from its environment: the tests set the poll
   and settle variables (`LAGRANGE_PREPUSH_POLL`, `LAGRANGE_EDGE_SETTLE`)
   to the lowest values at which the module passes 20 times in a row; the
   defaults in `priv/bin` stay.
2. `copy/1` clones with copy-on-write: `cp -c -Rp` on macOS (APFS),
   `cp --reflink=auto -Rp` on Linux, `cp -Rp` when the clone flag is
   refused. The fresh tree per test stays.
3. Tests that write nothing to the tree (task 4.1 lists them by a write
   check) read the module's template directly and skip `copy/1`.
Rejected: merging scenarios onto one helper run (it ties test names
together and hides which assertion failed), and asserting the settle once
per describe (a regression in one test's settle would pass).

## Reuse record

- `Gatehouse.Tests.TimeBudget.judge/2`: its options pattern
  (`durations:`, `selected:`, `rerun:`) takes one more; no new module.
- `Ops.Tiers.entries/0` and the tier machinery of `testing/FR-031`,
  `testing/FR-1041`: D3 adds an entry, not a mechanism.
- `LagrangeHost.LoopHostCase.copy/1` and `once`: D4 changes one command
  and adds a read-only path; the converge-once pattern of
  `make-tests-fast-by-construction` stays.
- `Gatehouse.Tests.SuiteChecks`: considered for D4's write check and not
  used; it counts modules, it does not watch files. Task 4.1 compares the
  tree's file times before and after each test instead.

## Enforcement

`testing/FR-1425/S1` and `S2` in
`packages/gatehouse/test/gatehouse/tests/time_budget_selection_test.exs`;
`testing/FR-1338/S1` in `ops/test/long_pole_split_test.exs` once SCR-001
is applied; the loop host tests themselves for D4, each lever kept only
with a fault-injection check in its task.

## Risks / Trade-offs

- [A race regression slips past 5 runs] → The nightly proof runs all 20;
  SCR-001 states the cost. A red there is a red on `main` within a day.
- [A shorter poll makes the helper tests flaky under load] → D4.1 keeps a
  value only after 20 passes in a row at the host's normal load, and the
  flake ledger names any later failure.
- [A clone shares blocks and a test sees another's write] → Copy-on-write
  copies on the first write; each test still gets its own path.

## Migration Plan

None. Each part rolls back alone: the `select:` option, the tier tag, the
environment values and the copy command.
