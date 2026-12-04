## Context

`mix gatehouse.affected` has three selections (`packages/gatehouse/lib/gatehouse/tests/affected.ex:263-282`): the
files without a recorded pass (no flag), the files whose closure a diff
reaches (`--since REF`), and the same from the base's fork (`--since-base`,
`testing/FR-1374`, `testing/FR-1375`). Passes are recorded for every run
the lanes start, whatever the selection (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:235`), keyed by the hash
of the test's closure and the environment fingerprint
(`tie-a-recorded-test-pass-to-the-lane-environment`, approved). On the same
tree the key is the same, so a pass from the first gate run is valid for the
rerun.

## Goals / Non-Goals

Goal: a rerun of the diff selection on the same tree runs only the files that
failed or never finished. Non-goal: a new store, a new key, or a change to
the first run of a tree.

## Decisions

### D1. A flag that filters, not a new mode

`--unpassed` filters the output of whichever selection runs. In `choose/3`
the result `[{test, cause}]` of `since/2` or `since_base/1` passes through
`Closure.unpassed_in/3` and the whole-file skip check that the no-flag branch
already does. The no-flag branch is unchanged, so `--unpassed` alone selects
the same files.

Rejected: a setting `tests: [diff_subtracts_passes: true]`. A product that
runs the diff selection in `prepush` as well as `precommit` needs the full
diff selection in one and the reduced one in the other; a flag per alias step
says that, a setting cannot.

### D2. No fork still subtracts

With no fork every file is selected with cause `no fork` (`testing/FR-1375`).
Passes keyed on the closure remain valid there, so `--unpassed` reduces that
selection too. A product that wants the whole suite on no fork drops the
flag.

### D3. Explain says what was dropped

A dropped file is a decision the person may question. `--explain` prints
`<file>: recorded pass` or `<file>: recorded skip` for each dropped file,
and the count line reads `N of M test files selected (K with a recorded
pass)`.

## Evidence

- `packages/gatehouse/lib/gatehouse/tests/affected.ex:22-29`: the switches;
  no flag combines a diff with the store.
- `packages/gatehouse/lib/gatehouse/tests/affected.ex:263-282`: `choose/3`; only `{nil, _}` reads the store.
- `packages/gatehouse/lib/gatehouse/tests/affected.ex:287-299`: `since_base/1` returns the fork diff or every test.
- `packages/gatehouse/lib/gatehouse/tests/closure.ex:635-641`:
  `unpassed_in/3`, the filter to reuse.
- `packages/gatehouse/lib/gatehouse/tests/lanes.ex:235`: every lane run gets
  `GATEHOUSE_TEST_PASSES`, so diff runs record passes.
- RESHER `220-rerun-only-unpassed-test-files-on-the-same-tree`, design.md
  Context and D3, MEASURED 2026-11-23 from
  `/home/dev1/loops/_loop/gates/*-precommit-*.log` (17 to 22 Nov 2026): 27
  trees gated more than once, 38 extra runs of the same tree, 151 765 s in
  total, median 3915 s; 0 to 10 failed tests before a rerun, median 3; 6 of
  38 reruns green. One test file takes median 5.8 s, p90 44.1 s (RESHER
  `.git/gatehouse-test-durations`, 361 files).

## Risks / Trade-offs

- A pass recorded under a closure that misses a dynamic dependency carries to
  the rerun. On the same tree the code is the same; inputs outside git are
  caught by the product's `prepush`, which runs without the flag.
