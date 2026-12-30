## Why

The function-level selection of tests reads Elixir source text and guesses
what it calls (`packages/gatehouse/lib/gatehouse/tests/reach.ex`, 1,155
lines). Each gap found so far needed one more rule, and a wide rule makes
an unrelated line select most of the suite. Its two latest rules left 94
missed calls in `lagrange_admin_kit` on 2026-12-29 (design, Evidence).

The compiler already knows these calls. A prototype of about 190 lines that
reads the compiler's own record missed no call in the two packages it was
built on, and selected 106 tests for a changed gatehouse file where the
parser selects 299. Three readers of compiled code already stand in the
repository, `Gatehouse.PackageSurface.Callers`,
`Gatehouse.UiReachability.Calls` and `Gatehouse.Doctests`, and none serves the
selection.

## What Changes

- One graph of links between code, built from the compiler's record
  (`testing/FR-12202`). The key, the selection and the other readers use it.
- Each link says where it came from, and `--explain` prints that
  (`testing/FR-12203`).
- Code found at run time or by its name is declared: one finder function, the
  tasks a gate step runs, the modules a generator's template calls
  (`testing/FR-12204`).
- A file with no compiler record reaches its whole module closure, and every
  other file keeps its function-level links. A place no rule can follow is listed (`testing/FR-12205`).
- Recorded test runs find missing links. They add a link and never take one
  away (`testing/FR-12206`).
- A new rule brings one example and the miss it fixes, and stays within a
  size limit (`testing/FR-12207`).
- The other readers move one at a time, and each move deletes the old reader
  (`testing/FR-12208`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-12202` to `testing/FR-12208`.

## Non-Goals

- Turning function-level selection on by default. That stays task 5.2 of
  `select-tests-by-the-functions-they-reach`, after a replay with no miss.
- Dropping the full check after a `main` move. Every mode missed calls in the
  packages the prototype was not built on.
- A new gate step.
- Reading the lock file or a `mix.exs` dependency list. That stays with
  `key-tests-over-the-lock-rows-they-reach`.
- Replacing `Gatehouse.Graph` and `mix gatehouse.graph`, which check layers
  and contexts.
- Following code that a test runs as text in another VM.

## Metric

`calls_the_graph_missed`: calls into the repository that a test file makes
when it runs alone and that its closure does not hold, over the traced
packages. On 2026-12-29 the prototype missed 0 in gatehouse and
`lagrange_admin_kit`, 7 in `lagrange_kernel` and 168 in `lagrange_engine`; the
last two were counted in shared runs, so they are upper bounds. The target is
0 in all four. The mean number of tests selected per changed library file is
read beside it, since a graph that links everything misses nothing.

## Impact

- `packages/gatehouse`: new `Gatehouse.CodeLinks`; `Tests.Reach`,
  `Tests.Closure`, `Tests.Recorder`, `PackageSurface.Callers`,
  `UiReachability.Calls`, `Doctests`, `CompileConnected` and
  `mix gatehouse.reach`.
- `packages/lagrange_resource`: new `Lagrange.Discovery`; its callers in
  `lagrange_kernel` and `lagrange_test_kit`.
- Two approved changes have an accepted SCR each:
  `select-tests-by-the-functions-they-reach` (`scr/011`) and
  `select-tests-by-what-they-cover` (`scr/001`).
