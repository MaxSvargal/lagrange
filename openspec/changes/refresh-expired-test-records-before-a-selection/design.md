## Context

`testing/FR-12202` records the links of each source and test file under a key
that holds the text of the files it was compiled against. `testing/FR-12205`
gives a file with no valid record its module closure. A library file gets its
record again from the compile before a selection. A test file got it from its
next run alone.

## Decisions

1. **The refresh is part of a selection, not of the graph.** The first
   version loaded every test file without a record while the graph was built,
   also for a change that selects every test. A load of all 1,396 files took
   350 s on this tree. A selection knows which of them it is about to widen for.
2. **A prediction decides.** For each app the run takes the share of its
   recorded test files that the selection left out, and expects the same share
   of the others. An app with no recorded test file counts with all of them.
   MEASURED 2026-12-30 over one function in each of 2,632 library files: 584
   changes (22 %) load, 397 files each, and spare 203 runs each. With 0.86 s
   for a run, 0.05 to 0.2 s for a load and 35 s for the compile and the second
   graph, a load saves 60 to 120 s on average. 206 to 218 of the 584 cost more
   than they save the first time. The prediction is least exact in
   `lagrange_loop`, 83 predicted on average and 40 true. The records stay for the next selection.
3. **50 files.** 50 runs of 0.86 s are 43 s, the price of the second graph
   and the compile. A limit on the share of an app changed no figure, so there
   is none.
4. **A loaded file registers its tests and runs none.** Its record is the one
   a run writes: 12 of 12 test files gave the same record on 2026-12-30. The
   fixtures that `test_helper.exs` requires are loaded first. The helper itself
   is not, because it starts what a run needs.
5. **A file that does not load costs only itself.** Each file is loaded in its
   own task. A failure is printed with its reason, and the file keeps its
   module links.
6. **A record is not a change.** `Affected.moved/4` builds the graph after the
   run without the records that the graph before it lacked, so the two are
   compared on the same terms.
7. **Marks instead of a walk for each test file.** Each node carries an
   integer with one bit for each test file. Tarjan's walk closes a component
   after all it reaches, so one pass in the reverse order hands the bits on.
   MEASURED 2026-12-30 at load 65: all keys in 6.3 to 9.4 s, 39.2 s before,
   with the same bytes for 3,280 test files. The graph builds in 14.8 s, 17.3 s
   before, with a peak heap of 721 MB, 1,040 MB before. All records are read
   in 8.5 s, 12.1 s before.

## Risks

- A test file whose top level has an effect has it on a load too, as it has on
  each run.
- The prediction is wrong for a change unlike the ones before it. The price is
  one load, or one wide run as before. The selection stays complete either way.

## Forward review

### Related changes

Builds on `build-one-dependency-graph-from-the-compiler` (`testing/FR-12202`,
`testing/FR-12205`) and `select-tests-by-the-functions-they-reach`
(`testing/FR-1297`). It changes no requirement of either. Task 1.3 of the
second, the time of the graph against the module graph, stays open.

### Options

Two-way door: the load is one step of a selection. The other ways were a load in every graph build (Decision 1), a
setting, and a nightly refresh on the check host. The last does not reach the
checkout that selects.

### Load and time budget

At most two apps load at once. All 1,396 files, the compile of every package,
the second graph and the second selection took 350 s at load 65 on 14 cores.
`lagrange_loop` alone loads 546 files in 28 s.

### Complexity

The walk is linear in nodes and edges, and each step joins two integers of one
bit for each test file. The prediction is linear in the test files.

### Resource bounds

One record for each file and dependency state, as before, pruned by age. A load holds one VM for each of two apps.

### Recursion and re-entry

A selection loads at most once. A file that did not load has no record, and
the next selection predicts again: the recorded files of its app then bound
the share, and one file is far below 50.

### Failure and degraded mode

An app that does not compile is named and keeps its module links. A selection
never fails for a load.

### Security and tenancy

None. A load runs the code a test run would.

### Public interface

`Gatehouse.CodeLinks.load/3` is new. `Marks` is internal.

### Observability

The run prints `loading N test files that have no compiler record`, and each
file that does not load with its reason.

### Second and third step

A better prediction for `lagrange_loop`. Then a refresh that the check host
shares, so that a checkout reads records others made.
