## Context

See proposal.md, "Why". Today's selection, all in `packages/gatehouse`:

- `Gatehouse.Tests.Affected.select/3` parses the flags, `since_base/1`
  takes the base from `Gatehouse.Base.ref/1` and the fork from
  `Gatehouse.Base.fork/2`, and `since/2` diffs the fork against the working
  tree and hands the changed and removed files to
  `Gatehouse.Tests.Closure.affected_in/3` (module or node graph).
- `Gatehouse.Tests.Lanes.affected/2` passes its argv to `Affected.select/3`
  unchanged, so a new flag reaches `mix gatehouse.affected` and a product's
  precommit alias with no change there.
- `Gatehouse.Tests.Recorder` is the ExUnit formatter every Lagrange
  package's `test_helper.exs` attaches (`Recorder.attach/0`); it records
  passes and prints `closure miss:` lines in a full run.
- `Gatehouse.CompileConnected` runs `mix xref graph` per project in-process.

## Goals / Non-Goals

Goals: a per-test-file module map recorded by a coverage run and shipped by
git; a selection that is never less sound than `testing/FR-1374` for a case
the map cannot see; a measured miss rate. Non-goals: proposal.md.

## Decisions

### D1. The map: per test file, per module, plus an app load set

`:cover` counts calls per module and function; the recorder reads module
call totals with `:cover.analyse(Modules, :calls, :module)` at each ExUnit
`module_started`, `module_finished` and `suite_finished` event. The modules
whose total grew since the last reading go to every test file whose module
is running at that moment, or to the app's load set when none is
(`testing/FR-1381/S1` to `S3`). A pure reducer `Coverage.step/3` takes the
state, the event and the reading, so the attribution is tested without
`:cover`.

Concurrency over-attributes, never under-attributes: two async modules that
overlap share what either ran (`S2`). Running each file alone would be
exact but costs one VM start per file (1612 files); the nightly run can pay
for overlap, not for that.

Alternatives: per test (`test_started`/`test_finished`): finer, but a
selection runs files, so the extra precision buys nothing. Function-level
counts: the node graph of `testing/FR-1296` could use them, a later change
(proposal.md, "Non-Goals").

### D2. Recording starts in `Recorder.attach/0`

With `GATEHOUSE_COVERAGE_DIR` set, `Recorder.attach/0` cover-compiles every
loaded or loadable repository module (beams under the root's `_build` whose
`compile` source lies under the root and outside `deps/`) and adds the
coverage formatter. Every repository module already loaded at that point
(application start ran it) goes to the load set, because its code may have
run before counting began. Each VM writes its part to
`GATEHOUSE_COVERAGE_DIR/<app>-<os pid>.etf` at `suite_finished`.

Alternative: Mix's `test_coverage: [tool: ...]` starts before the
applications and would shrink the load set, but it needs a line in every
package's and product's `mix.exs`. Kept as a follow-up once the load set's
size is measured (task 5.1).

### D3. The map lives in git under `refs/gatehouse/coverage`

`Coverage.publish/3` writes the merged map as `map.etf` (term_to_binary,
compressed) in a one-file tree, commits it with no parent and the message
`coverage of <sha>` plus the trailer `Coverage-Version: <n>`, and moves the
ref. `Coverage.read/1` reads the ref's blob and checks the version.

Why git: every clone already fetches from the mirror, the mirror is where
`green` and `lagrange-green-full` live, and a ref needs no new service,
credentials or artifact store. Alternatives: a file beside the pass store
(local only, does not reach a lane on another host), the gate slot's
offload host (a network call inside precommit), git notes (keyed by
commit, but one map is all a reader needs).

The map also holds `compile: %{file => [file]}`, direct compile-time edges
from `mix xref graph --label compile --format plain` per project (D5), and
`defs: %{file => [module]}`.

### D4. Selection by the map, the static selection for what it cannot see

`--by coverage` is valid only with `--since-base`. Given the map at commit
M, the fork F and the working tree W:

1. Usability (`testing/FR-1383`): a ref, a readable blob, the reader's
   version, M an ancestor of F (`git merge-base --is-ancestor`), and
   `git rev-list --count M..F` at most `max_behind`. Otherwise one
   `coverage: <reason>` line and every test.
2. Recompiled modules R of a diff: the modules the `defs` of M, and the
   current parse (`Closure.defined/1`) for new files, give the changed and
   removed `.ex` files, closed over reverse `compile` edges.
3. Drift D = R of M..F. A test is *unknown* when the map holds no set for
   it, its file changed in M..W, or its set or its app's load set meets D.
4. Static set S = `Affected.since(graph, F)` (today's `testing/FR-1374`
   selection, the same graph and mode).
5. Selected: for an unknown test, its entry in S. For a known test, the
   first of: a module of R(F..W) in its set or its load set (cause: the
   module); its own source names a module of R (cause: the module); a
   changed file in F..W that is not a `.ex` file under `sources:` selected
   it in S (cause: S's cause).

Why per-test fallback and not union with S: the union would select
everything S selects and narrow nothing. Why not intersect with S: a known
test the map selects and S does not is either D1's over-attribution or a
run-time reach S cannot see (a module named in config, `apply/3`); the
second is a static miss the map catches, so the map's evidence stands.

Rule 5's own-source clause covers macros and `use` expanded inside a test
file while it loads: that code runs at compile time and leaves no count
for the file.

### D5. Compile edges from the same build as the coverage run

`Gatehouse.CompileConnected` gains `measure(root, label)` with `"compile"`
beside today's `"compile-connected"`; the record task calls it on the
build the run used and stores the edges with paths relative to the root.
Reusing the in-process xref keeps one way to read compile edges.

### D6. Misses in the full run

`Recorder` already prints `closure miss:` lines when a full run fails a
test whose key had passed. A full run with a usable map adds the coverage
check of `testing/FR-1384`: the coverage selection from M to the run's
tree, against the failing files. The ledger is a TSV beside the pass store
(`Store.beside(store, "coverage-misses.tsv")`), one row per run, appended.
`mix gatehouse.coverage.misses` sums it. A miss is a measurement, not a
failure (proposal.md, "Non-Goals").

### D7. The nightly recording

`lagrange-green` already proves the tip whole each night in a seat's clone
(`deployment/FR-295`). After a pass it runs
`mix gatehouse.coverage.record --publish` in the same clone, then
`git push <mirror> refs/gatehouse/coverage` from the clone (a push inside
the host, to its own mirror). A failure writes `lagrange-coverage-failed`
and never changes the proof's outcome (`deployment/FR-430/S2`).
`lagrange-lane-gate` adds `+refs/gatehouse/coverage:refs/gatehouse/coverage`
to its fetch. On the developer Mac, `git fetch server
refs/gatehouse/coverage:refs/gatehouse/coverage` brings the map; it is not
fetched by the selection itself, so precommit makes no network call.

### Enforcement

The rules are enforced by code paths, not prose: the usability check runs
before any selection (`testing/FR-1383`), the static fallback is the same
function `--since-base` calls, and the miss ledger is written by the
recorder of every full run. The full run on `main` with the module closure
(`testing/FR-004`, `block-the-next-landing-on-a-red-full-run`) stays the
safety net.

## Reuse record

| Candidate | Found | Adopted |
|---|---|---|
| `:cover` (OTP) | per-module call counts, `analyse/3` | yes, the counter |
| `mix test --cover` default tool (`Mix.Tasks.Test.Coverage`) | one aggregate per run, HTML/summary output | no: no per-test-file split |
| `test_coverage: [tool:]` hook of `mix test` | starts before the applications | not now (D2), follow-up |
| `Gatehouse.Tests.Recorder` | the formatter every package attaches, full-run miss lines | yes: attach point and miss report |
| `Gatehouse.Tests.Affected.since/2`, `Closure.affected_in/3` | the static selection | yes: the fallback (D4) |
| `Gatehouse.Tests.Closure.defined/1` | modules a source defines | yes: new files' modules |
| `Gatehouse.Base.ref/1`, `fork/2` | base and fork | yes |
| `Gatehouse.CompileConnected` | in-process `mix xref graph` | yes, extended with a label (D5) |
| `Gatehouse.Tests.Store.beside/2` | files beside the pass store | yes: the miss ledger |
| `Lagrange.Engine.Test.CoverageFormatter` (`engine/FR-597`) | pipeline declarations reached | no: engine pipelines, not modules |
| `Gatehouse.Tests.ReachReplay` (`select-tests-by-the-functions-they-reach`) | mutation replay of a selection | not now: the full-run ledger measures real misses; a replay by coverage is a follow-up |
| excoveralls | not a dependency | no: adds a dependency for an aggregate report |

## Risks / Trade-offs

- [Code run before recording starts is unattributed] → every module loaded
  before `attach/0` goes to the load set (D2); a wide load set narrows
  less but misses nothing.
- [Compile-time code expanded in a test file leaves no count] → the
  own-source rule (D4.5); the miss ledger measures what is left.
- [Code reached through a data file or config changes at runtime] → a
  changed non-code file is decided by the static selection (D4.5).
- [A day of `main` between M and F hides new reach] → drift makes those
  tests unknown and the static selection decides them (D4.3);
  `max_behind` bounds the rest.
- [The coverage run is 2 to 5 times slower than a plain run] → it runs at
  night after the whole proof; its duration is recorded by task 5.1.
- [Map size] → about 1612 files times their modules; compressed ETF in one
  blob. Measured by task 5.1.

## Migration Plan

Nothing changes until a caller passes `--by coverage`. Rollback: drop the
flag from the caller; delete the ref.

## Open Questions

- Whether the developer Mac should fetch the ref in the session hook or by
  hand. Either way the selection reads only the local ref.
