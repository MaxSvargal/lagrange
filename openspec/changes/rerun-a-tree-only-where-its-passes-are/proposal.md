## Why

RESHER's approved change
`220-rerun-only-unpassed-test-files-on-the-same-tree` (resher@bdf343114e:openspec/changes/220-rerun-only-unpassed-test-files-on-the-same-tree/design.md,
D3 and D4) asks Lagrange for two things. P1 is a test selection that intersects
the files `--since-base` selects with the files not yet passed on the same tree;
P2 is a store the seats of a host share. Two approved Lagrange changes answer
them already, and this draft extends those instead of writing them again:

- P1 is `testing/FR-1532` of `select-diff-tests-that-have-no-recorded-pass`
  (`mix gatehouse.affected --since-base --unpassed`). On main,
  `packages/gatehouse/lib/gatehouse/tests/affected.ex:263-299` still returns
  the diff selection untouched, so 0 of its 3 tasks are done.
- P2 is `testing/FR-1533` of `share-the-test-pass-store-across-a-hosts-seats`
  (a store path outside the git directory) and `deployment/FR-568` of
  `answer-a-seat-report-without-compiling` (the converge creates the stores).
  Its non-goal is explicit: it does not send a rerun to the seat of the first
  run, because that would fight the finish-time choice.

What neither covers is the orchestrator side of 220's task 3.1 and 4.1, and two
holes in P1's use:

1. **The loop's route does not know a tree was gated.** The loop gate picks a
   seat by the duration of the gate kind from the seat's history, and the tree
   is not an input
   (`packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:22-50`,
   `packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:263`). A rerun of a tree
   that was red at 9664 s of predicted work is estimated like a first run, so
   it can go to a seat with no passes (the store is per host, so another
   host never has them) while a seat that holds them is a little busier.
2. **A product must edit its alias to use the flag.** `--unpassed` is a switch
   of the task, so RESHER's `mix.exs` alias would carry it. RESHER's 220 task
   2.2 marks that edit a person commit. A `.gatehouse.exs` row
   `tests: [unpassed: true]` would let the product opt in once, in the file
   `.gatehouse.exs` that Lagrange's own tooling reads.
3. **An empty selection has no stated verdict.** When every selected file holds
   a pass on the tree, 220's D2 says the rerun is green. FR-1504 selects
   nothing then, and what the gate does with 0 files is unstated.

The measurements are in design.md, `## Evidence`.

## What Changes

- **`testing/FR-1521`: a product turns `--unpassed` on in `.gatehouse.exs`, and
  an all-passed selection is a stated green.** `tests: [unpassed: true]` makes
  the diff modes behave as if `--unpassed` were given; the flag
  `--no-unpassed` turns it off for one run. A selection that `--unpassed`
  reduces to 0 files from N ends the test step green, prints `0 of N test files
  selected: every file has a recorded pass on this tree` and records
  nothing. A run that selected files and failed some records the failures as
  today.
- **`coding-loop/FR-823`: the loop route estimates a rerun by the unpassed
  files of each seat.** A seat's report gains `remaining`: for each tree whose
  last gate there ended red, the recorded seconds of the files with no pass
  (`mix gatehouse.affected --unpassed --seconds`, from the durations the seat
  keeps). `Lagrange.Loop.Gate.Route.choose/3` takes the tree and, for a rerun,
  estimates each seat by `remaining` for that tree plus the seat's fixed
  overhead; a seat with no entry for the tree keeps the kind's duration. Ties
  and the rest of `testing/FR-1347` stand. The decision line names the tree
  and each seat's estimate.

## Non-Goals

- Writing `--since-base --unpassed` or the shared store: `testing/FR-1532`
  and `testing/FR-1533` stand as approved.
- Pinning a rerun to the seat of its first run. The estimate does it only when
  the seat is also faster, as `testing/FR-1347` asks.
- Sharing passes between hosts: the key holds the environment, so a pass from
  another host rarely matches.
- Editing RESHER's `mix.exs`, its `test/test_helper.exs` or its 220 change;
  RESHER's own tasks 2.1 to 2.3 and 4.1 stay its own.
- `mix prepush`: the whole suite runs there as before.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1521` (added).
- `coding-loop`: `coding-loop/FR-823` (added).

## Impact

- `packages/gatehouse/lib/gatehouse/tests/settings.ex`, `packages/gatehouse/lib/gatehouse/tests/affected.ex`,
  `packages/gatehouse/lib/mix/tasks/gatehouse.affected.ex`: the setting, the
  switch and the empty-selection line.
- `packages/gatehouse/lib/gatehouse/heavy_run/seat.ex`: `remaining` in the
  report.
- `packages/lagrange_loop/lib/lagrange/loop/gate/route.ex`: the tree argument and
  the estimate.
- A product pins the new Lagrange ref to use the setting; one that does not
  see no change.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Rerun of a red tree: items selected | 57 of 64 items, 7037 s predicted of 9664 s (MEASURED 2026-11-24) | the unpassed files only |
| Reruns the loop routes by the kind's duration | every rerun | 0 for a tree whose seat holds its passes |
| Product aliases that must carry `--unpassed` | 1 (RESHER 220 task 2.2, person commit) | 0 |
