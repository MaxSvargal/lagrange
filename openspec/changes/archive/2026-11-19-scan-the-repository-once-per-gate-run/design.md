## Context

The owner asked: are there heavy tasks it would pay to rewrite in Rust?
This change holds the measurements behind the answer, then fixes the
largest cause the profile found in the scanners. The answer is no: no
heavy item is CPU-bound in Lagrange's own code and also beyond caching,
sharing a parse, parallelism or doing less.

Method, MEASURED 2026-11-05 on the dev machine (14 cores) in a fresh
worktree of `main` at aa77e665a: `/usr/bin/time -l`
around each command, 3 runs, median; the 1-minute load is read before
each run and shown beside it. Runs waited for a load under 10 when it
came; profiles (`:tprof` call time, and a trace of `System.cmd/3`) ran
in a `mix run --no-start` VM at load 14 to 30 and are shares, not
timings. The catch ledger (`.git/gatehouse/ledger.tsv`, 54,196 rows,
2026-10-28 to 11-05) gives per-step durations over real runs.

### Whole commands

| Item | Wall | User + sys CPU | Max RSS | Load |
|---|---|---|---|---|
| `mix openspec.check` | 11.6 s | 14.0 s | 422 MB | 6.7 to 8.5 |
| `mix precommit`, clean tree | 8.2 s | 11.3 s | 438 MB | 7.2 to 8.1 |
| `mix precommit --all` | 114.5 s (104 to 203) | 108 s | 676 MB | 7.2 to 9.8 |
| hook `precommit.sh`, not a commit | 0.03 s | 0.01 s | 2 MB | 10.6 |
| hook `scoped-tests.sh`, not a test file | 0.03 s | 0.00 s | 2 MB | 10.6 |
| hook `commit-msg` | 0.04 s | 0.03 s | 2 MB | 10.6 |
| hook `session-start.sh`, stamped | 3.3 s | 4.5 s | 244 MB | 11.3 to 12.0 |
| `elixir -e ':ok'` | 0.20 s | 0.42 s | 86 MB | 10.7 |
| `MIX_ENV=test mix compile`, no-op | 4.74 s | 6.9 s | 437 MB | 12.1 to 13.7 |

### Steps (median of 3, inside the gate; parallel steps overlap)

| Step | Wall | Root cause |
|---|---|---|
| `boundary.packages` (`--all`) | 107.3 s | compile: `mix compile --force` per package |
| `ansible_lint` | 39.7 s | external tool (Python) |
| `gettext` | 29.5 s | compile: `gettext.extract` recompiles each package |
| `source_rules` (`--all`) | 22.5 s | redundant work: 146 `git` processes, 15.1 s |
| `package_surface` | 18.2 s | CPU in our code, no cache; 153 `git` processes |
| `shellcheck` | 6.9 s | external tool |
| `registries` | 6.3 s | redundant work: 309 `git` processes, 7.1 s |
| `described_actions` | 6.0 s | BEAM code loading (1.8 s alone) |
| `ash_codegen` | 5.5 s | BEAM boot and compile per project |
| `spec refs` (openspec.check) | 3.8 s | I/O and code loading; 1 `git` process, 0.42 s CPU |
| `dead_paths` | 2.6 s | redundant work: 45 `git` processes |
| `text` | 2.5 s | CPU: whole-file UTF-8 check and a regex per line |
| `gates.check` | 1.9 s | under the 2 s line |

### Scanners, attributed (`:tprof` call time shares)

| Scanner | Walk | Read | AST parse | Regex | Rest | VM CPU, warm |
|---|---|---|---|---|---|---|
| `spec refs` | 22% | 17% | 0.3% | 16% | 44% | 0.42 s |
| `cited ids` | 46% | 3% | 0.7% | 20% | 30% | 0.26 s |
| `scenario links` | 35% | 8% | 0.3% | 11% | 45% | 0.45 s |
| `text` | 1% | 1% | 0% | 30% | 68% (62% `String.valid_utf8?/1`) | 1.08 s |
| `docs.rules` | n/a | n/a | n/a | n/a | n/a | 0.11 s first run |
| `layers` | n/a | n/a | n/a | n/a | n/a | 2.6 s first run |
| `References.walk/2`, 1,870 lib files | 23% | 36% | cached | 0% | 41% | 1.1 s warm, 1.4 to 2.2 s cold |
| `package_surface` | 2% | 3% | 13% | 0% | 82% (`Macro` walks) | 20.2 s |
| `Ops.Layers.declaration/1` x 1,870 | 1% | 0% | 46% | 0% | 53% | 1.3 s |

AST parsing is under 1% of every scanner but `package_surface`, because
`Gatehouse.SourceCache` already keys parses by content. A shared parse
across steps would save little; a Rust parser nothing.

### The ledger, 2026-10-28 to 11-05

| Gate | Runs | Runs on 11-05 | Median run | Step seconds |
|---|---|---|---|---|
| `precommit` | 1,667 | 326 | 53.9 s | 48.4 h |
| `prepush` | 305 | 57 | 177.7 s | 56.0 h |
| `openspec.check` | 984 | 118 | 7.7 s | 3.7 h |

Largest step totals: `affected` (prepush tests) 27.5 h, `source_rules`
9.9 h, `boundary.packages` 9.2 h (precommit) and 5.2 h (prepush),
`package_surface` 7.7 h, `canary` 6.0 h, `packages compile alone` 4.9 h,
`package_repeat` 4.9 h, `ash_codegen` 3.6 h, `sobelow` 3.2 h,
`registries` 3.0 h.

### Rust, item by item

A Rust candidate needs all four: CPU-bound in our code; not fixable by
a content-hash cache, a shared parse, `Task.async_stream/3` or doing
less; a self-contained boundary; an oracle. Only `package_surface` and
`text` pass the first; both fail the second
(`cache-the-package-surface-scan-by-content`, and D3 here). Every other
heavy item is compile, BEAM start, an external tool, a database, or a
`git` process. Off-the-shelf options checked: ripgrep would replace
`text`'s scan but is a new host dependency for a 1 s step; tree-sitter-elixir
gives a tree that differs from `Code.string_to_quoted/2`, so every rule
would need porting; a resident BEAM for hooks saves nothing, since the
per-tool-call hooks start no BEAM.

## Decisions

### D1. One listing per run, filtered by prefix

`Gatehouse.Gates.run/1` wraps the whole run in
`Gatehouse.SourceCache.memoized/1`. `list_files/1` lists the
repository root once (`git ls-files -z --cached --others
--exclude-standard`) and a directory's files are the entries under its
prefix. A directory inside a nested repository or an ignored directory
keeps today's path (its own `git` call), so S2 holds.

### D2. One diff per run

`TestHygiene` and `NewExports` read `git diff` and `git ls-files
--others` through `Gatehouse.SourceCache.once/2` keyed by the root and
the argument list, so 14 package roots share one call.

### D3. A lead-byte prefilter in the text step

Before splitting a file, `Gatehouse.Text` runs `:binary.match/2` for
the lead bytes the checked blocks have in UTF-8: `0xD0` to `0xD4`
(U+0400 to U+052F), `0xE1 0xB2` (U+1C80 to U+1C8F), `0xE2 0xB7`
(U+2DE0 to U+2DFF) and `0xEA 0x99`, `0xEA 0x9A` (U+A640 to U+A69F). A
file without one has no finding; one with a match takes today's path.

## Reuse record

- `Gatehouse.SourceCache.memoized/1` and `once/2`: reused.
- `Gatehouse.SourceRules.listed/3`: kept, reads the shared listing.
- Considered: ripgrep for `text` (rejected: a host dependency for a 1 s
  step); a Rust scanner (rejected above).

## Enforcement

`testing/FR-1055/S1`, `S2` and `testing/FR-1056/S1` in `gatehouse`'s
suite, with a counting `git` wrapper.

## Risks / Trade-offs

- **A step that writes a file mid-run** would see a stale listing.
  Precommit steps are checks, never mutations (`docs/agents/gates.md`);
  `mix fix` runs outside a memo.

## Measurements

MEASURED 2026-11-19 on the owner's Mac (14 cores), in the lane of this
change, one `mix gatehouse.step <step> --all --format json` run each
with a counting `git` wrapper first on the PATH. Before: `land/1118f`
at `6e7cb7d26` (task 1.1). After: the same tree with task 2.1 applied.
`git` processes include the 24 that Mix starts for path dependencies.

| Step | `git` before | `git` after | Wall before | Wall after | 1-minute load before / after |
|---|---|---|---|---|---|
| `source_rules` | 1,472 | 237 | 69.37 s | 61.61 s | 11.53 / 9.61 |
| `registries` | 460 | 26 | 22.12 s | 9.74 s | 9.75 / 11.11 |
| `dead_paths` | 104 | 26 | 6.77 s | 5.25 s | 9.70 / 10.24 |
| `package_surface` | 455 | 164 | 37.85 s | 16.72 s | 9.32 / 9.98 |
| `text` | 28 | 26 | 15.15 s | 8.53 s | 12.82 / 8.66 |

Against the targets of task 2.2: the listing itself is now 2 processes
per step (`ls-files` and one batched `check-ignore`), within 3. The
other processes are not listing: in `source_rules`, 184 `git log` of
`test_integrity`'s `Base.person_commit/3`, one per test file changed
against `main`, and about 29 from other rules; in `package_surface`,
about 138 reads of the base's snapshots and CHANGELOG history (`show`,
`log -S`). The `source_rules` wall target of 10 s is missed: one
`person_commit` `git log` takes 0.02 s, so the remaining time is CPU in
the rules, not `git`. Batching the 184 `git log` calls into one would
change how `git` simplifies history per path, so it stays per file.

The `text` scan, MEASURED 2026-11-19 on the same Mac in the lane, as
`:erlang.statistics(:runtime)` around `Gatehouse.Text.findings/1` over
the lane root (10,832 listed files), four calls in one VM under
`mix run`, outside a memoized run:

| `text.ex` | VM CPU per call | Wall per call | 1-minute load |
|---|---|---|---|
| `6e7cb7d26`, every text file split | 1,701 to 1,819 ms | 2.16 to 2.62 s | 16.2 to 16.9 |
| with the prefilter | 373 to 493 ms | 0.92 to 1.79 s | 18.3 |

A second run with the prefilter, 22 to 28 ms of it the listing, gave 382
to 454 ms at load 14.0 to 14.5. The cut is 4.6 times; the target of
0.3 s, set from 1.08 s on a smaller tree at load under 9, is missed by
about 0.08 s at a load near 17. What is left is reading 10,832 files
and one `:binary.match/2` each. The whole `text` step, process start
included, ran 13.39 s wall at load 17.03, with output byte-equal to
task 1.1.

## Open Questions

- `source_rules` stays near 60 s on this tree after the listing is
  shared. Which rules spend it needs a `:tprof` profile, in a change
  of its own.
