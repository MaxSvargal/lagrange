## Context

See proposal.md, "Why". `Gatehouse.Tests.Recorder` is the ExUnit formatter
every Lagrange package's `test_helper.exs` attaches (`Recorder.attach/0`); it
records passes and prints `closure miss:` lines in a full run.

## Goals / Non-Goals

Goals: a per-test-file module map recorded by a coverage run and shipped by
git. Non-goals: proposal.md.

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

A reading is taken before the events that arrived meanwhile are read. ExUnit
only casts its events, so tests run on while the recorder reads, and a module
can start, run and finish between two readings. The growth of one reading
therefore goes to every test file running before it and to every one started
in the events read after it. It goes to the load set as well when no file was
running before. What a helper ran before the first event has a call total
above 0 at the first reading and goes to the load set.

Concurrency then over-attributes and does not under-attribute: two async
modules that overlap share what either ran (`S2`). Crediting growth only to
the files running at the reading lost whole files on 2026-12-29, three runs of
three. Running each file alone would be exact but costs one VM start per file
(1612 files); the nightly run can pay for overlap, not for that.
`testing/FR-12206` runs a file alone before it reports a link the map suggests.

Alternatives: per test (`test_started`/`test_finished`): finer, but
the graph's roots are test files, so the extra precision buys nothing.
Function-level counts: a later change (proposal.md, "Non-Goals").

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
package's and product's `mix.exs`. Kept as a follow-up once a recorded map
shows the load set's size.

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

The map holds no compile edges and no modules per file: the compiler records
of `testing/FR-12202` hold both.

### D4 to D6. Withdrawn (SCR-001)

They described the selection by the map, the compile edges it needed and the
count of its misses.

### D7. The nightly recording

`lagrange-green` already proves the tip whole each night in a seat's clone
(`deployment/FR-295`). After a pass it runs
`mix gatehouse.coverage.record --publish` in the same clone, then
`git push <mirror> refs/gatehouse/coverage` from the clone (a push inside
the host, to its own mirror). A failure writes `lagrange-coverage-failed`
and never changes the proof's outcome (`deployment/FR-430/S2`).
`lagrange-lane-gate` adds `+refs/gatehouse/coverage:refs/gatehouse/coverage`
to its fetch. On the developer Mac, `git fetch server
refs/gatehouse/coverage:refs/gatehouse/coverage` brings the map.

### Enforcement

`Coverage.read/1` refuses a map of another format version, and
`deployment/FR-430/S2` grades that a failed coverage run does not change the
proof's outcome.

## Reuse record

| Candidate | Found | Adopted |
|---|---|---|
| `:cover` (OTP) | per-module call counts, `analyse/3` | yes, the counter |
| `mix test --cover` default tool (`Mix.Tasks.Test.Coverage`) | one aggregate per run, HTML/summary output | no: no per-test-file split |
| `test_coverage: [tool:]` hook of `mix test` | starts before the applications | not now (D2), follow-up |
| `Gatehouse.Tests.Recorder` | the formatter every package attaches, full-run miss lines | yes: attach point |
| `Lagrange.Engine.Test.CoverageFormatter` (`engine/FR-597`) | pipeline declarations reached | no: engine pipelines, not modules |
| excoveralls | not a dependency | no: adds a dependency for an aggregate report |

## Risks / Trade-offs

- [Code run before recording starts is unattributed] → every module loaded
  before `attach/0` goes to the load set (D2).
- [Compile-time code expanded in a test file leaves no count] → the compiler
  records of `testing/FR-12202` hold those links.
- [The coverage run is slower than a plain run; by how much is not measured] →
  it runs at night after the whole proof; task 4.2 records its duration.
- [Map size] → about 1612 files times their modules; compressed ETF in one
  blob. Measured by task 4.2.

## Migration Plan

No selection reads the map, so nothing changes for a caller. Rollback: drop
the coverage run from `lagrange-green` and delete the ref.

## Open Questions

None.
