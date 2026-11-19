## Context

See proposal.md, Why. This branch is cut from lane `fast-openspec-check`'s
head `9d88a7007`, so its listing fixes are the base. What this change
reuses:

- The `no_root_walk` rule (`ops/lib/gates/source_rules/core.ex:35`) is an
  `only_in/6` over `packages/gatehouse*/lib/**/*.ex` and `ops/lib/**/*.ex`
  with a regex matcher and the `no_root_walk` seam
  (`ops/seams.exs:381`, four files with reasons), `exact: true`.
- `Gatehouse.SourceRules.listed/3`
  (`packages/gatehouse/lib/gatehouse/source_rules.ex:287`) lists tracked and
  untracked, not ignored, files, memoized per run under
  `Gatehouse.SourceCache.once/2`. Its `list_files/1` runs
  `git ls-files --stage --cached` and
  `git ls-files --modified --others --exclude-standard` (`:233` and `:234`)
  and keeps only the paths; the first prints each entry's object id.
  `Gatehouse.Glob.match?/2` matches a glob against the listing. `files/2`
  already routes a `**` glob through the same listing
  (`verification/FR-901`). These are the fix the rule's message names.
- `Gatehouse.SourceCache.fetch/4`
  (`packages/gatehouse/lib/gatehouse/source_cache.ex:21`) keys each result on
  `{scan, path}` and checks it against a SHA-256 of the file, read first
  (`:22`) on every call. Its rows live in one `.etf` file per scan under
  `_build/gatehouse_cache/`, named by the scan and the project root
  (`verification/FR-902`). Every scanning step calls it: `source_rules`
  (`lines/4`), `registries`, `complexity`, `references`, `package surface`,
  `scenario links`.
- `Gatehouse.SourceRules.Matchers.ast/1` gives the lines of the AST nodes a
  predicate holds for; `lines/4` caches them through `fetch/4`.
- `Gatehouse.Bookkeeping.AtBase.tree/1` extracts the base tree once per base
  commit, or returns `:none` with no base to compare.
- `.gatehouse.exs` already lists `ops/baselines/*.tsv` as kind `baseline` and
  gives `ops/baselines/*` the ratchet `ratchet: :down`;
  `Gatehouse.Bookkeeping.Raises` fails a raised row without a `# change:`
  tail (`verification/FR-1093`).
- Precedent for the oracle of D3: train 1117e's worktree-check fix
  (commit `132fc1f2c`) tests "a built dependency costs a few listings" by
  counting listings, not by time; `raw_file_test.exs` traces the node's
  file server under a `process_internals` seam row.

## Goals / Non-Goals

**Goals:** a new walk of any spelling is red at commit, with the fix in the
message; today's walks are counted and can only fall; the three hot steps
have a regression test against an ignored tree; a warm scan of an unchanged
tree reads no tracked file.

**Non-Goals:** see proposal.md.

## Decisions

### D1. An AST matcher replaces the regex

The rule keeps its name, globs, seam and `exact: true`, and swaps its
matcher for one `ast/1` predicate (about 30 lines) that holds for:

- a remote call `Path.wildcard`, `Gatehouse.RawFile.wildcard` or `RawFile.wildcard`,
  where the pattern is the first argument, or the left side of a `|>` into
  it; the node matches when the pattern's subtree holds a string with `**`,
  or holds no string at all (the glob is data);
- any call to `:filelib.wildcard` or `:filelib.fold_files`;
- a `def` or `defp` whose body calls `File.ls`, `File.ls!` or
  `:file.list_dir` and calls a local function of its own name.

Rejected: widening the regex. A data pattern is a bare variable on the
line, and a pipe splits the call across lines; only the AST sees both. A
module-attribute pattern (`@glob`) counts as data, which is conservative: it
lands in the baseline or the seam, never slips through.

### D2. Seam for the legitimate walks, a counted baseline for the rest

A walk stays when the seam names its file with a reason. The reasons the
seam accepts: it lists a build or dependency directory git ignores by design
(the worktree check), it lists one fixed directory the code names (one
archived change, one change's `specs/`), or its root is not a git checkout
(`Gatehouse.Tests.Closure`'s fixture roots). Every other walk found on the
day of task 2.2 goes in `ops/baselines/root_walks.tsv`, one
`<path>\t<count>` row per file, sorted.

The rule counts each file's matched lines against its row: more lines fail
on those lines, fewer fail on the row ("lower to N"), and a row whose file
has none fails as stale, so a fix shrinks the file in the same commit. A row
whose path the base's copy lacks fails as new, read through
`AtBase.tree/1`; with `:none`, or a base with no copy (the commit that adds
the file), no row is new. About 20 lines.

Rejected: one scalar ceiling of all walks (hides which file holds them, and
a fix in one file pays for a new walk in another); a file list with no
counts (a second walk in a listed file passes); dated debt rows (the
`give-every-ratchet-an-owner-and-an-end` mechanism is in progress, and no
one owns a pay-down date for these walks; Non-Goals).

### D3. The oracle counts listings and reads, not time

Each `verification/FR-1307` test builds one fixture checkout (tracked
sources, an ignored `_build/` of 2,000 nested directories, an ignored nested
worktree), runs the step's entry function (`Gatehouse.SourceRules.findings/3`,
`Gatehouse.Registries`' check, `Gatehouse.OpenSpec.SpecRefs.findings/1`)
inside a trace of the file server's `list_dir` requests and of
`:prim_file.list_dir` calls, and asserts no traced path is inside the two
ignored directories. A second run over the same fixture without them gives
the findings to compare. `verification/FR-1308/S1` traces the file server's
`read_file` requests the same way. The files are `async: false` and hold a
`process_internals` seam row each, as `raw_file_test.exs` does.

Rejected: a wall-time bound. At the Mac's load of 50 to 90 a bound loose
enough not to flake (several seconds) would not catch the 1117e walk, which
cost about 4 s; a count of listings or reads is exact at any load.
Rejected: running `git` and `find` under `dtrace`; the steps' own walks are
the VM's, and git skips ignored directories by itself.

### D4. Which steps are hot

`source_rules`, `registries` and `spec refs`: the three steps of the catch
ledger with the most runs (1,308, 1,183 and the `openspec.check` runs, per
`scan-the-repository-once-per-gate-run`'s Why) whose code globs the whole
tree. The worktree check walks `_build` and `deps` by design and has its own
listing-count test from train 1117e.

### D5. The scan cache keys an unchanged tracked file on its object id

`list_files/1` already parses each `--stage` entry; it keeps
`{path, object}` for the regular entries the `--modified` output does not
name, and `listed/3` stores that map in the run's memo as
`{:objects, root}` beside `{:listed, root}` (about 10 lines; no new git
call). `fetch/4` then computes its key before any read:

- the path is under `Gatehouse.Config.root()` and the run's map holds it:
  `{:object, id}`; on a hit it returns the cached value without reading;
  on a miss it reads the file, scans it and stores the row under that key;
- otherwise: read, `{:sha256, hash}` as today.

A file committed after a content-hash row was stored rescans once; a file
edited after an object-id row was stored is in `--modified`, so it takes
the content path. Rows of the old shape (a bare hash) never match either
key and drop at the scan's next save. About 30 lines in `fetch/4` and the
listing.

Outside `memoized/1`, or for a root no listing ran on, the map is empty and
every call takes the content path, so callers that run outside a gate run
keep today's behaviour.

## Risks / Trade-offs

- [The baseline starts at about 30 rows, and some will sit for long.] →
  Each row is visible with its count, a fix must lower it, and the Metric
  tracks the sum. Paying them down is not this change's scope.
- [The AST predicate misses a walk spelled through another helper, such as
  a local `defp glob(p), do: Path.wildcard(p)`.] → That helper's own call is
  flagged (its pattern is data), so the walk is caught at its one site.
- [A wrong cache hit reports a stale finding, or hides one.] → The object id
  names the index content, and git's `--modified` compares the work tree to
  the index with its racy-timestamp check, so an unchanged-by-git file has
  the index content. The one gap is a clean or smudge filter, under which
  the work tree differs from the blob; the repository's `.gitattributes`
  declares only merge drivers today. Task 3.3's test asserts the results
  equal a fresh scan.
- [A stat-dirty index (files touched, not changed) lists unchanged files as
  modified.] → They take the content path and cost what they cost today;
  never a wrong hit.

## Migration Plan

Task 2.2 writes the seam reasons and the baseline in the same commit as the
widened rule, so the gate stays green on landing. The cache needs no
migration: old rows miss once and are dropped at the next save. Rollback:
revert the commit; the old regex rule returns with its seam, and the cache
rescans each file once.

## Forward review

### Related changes

Searched 2026-11-17 by `grep -l` over `openspec/changes/*/proposal.md` and
`design.md` for "wildcard", "glob", "ls-files", "cache", and the living
specs for `verification/FR-901`, `FR-902` and `FR-903`. Extends
`verification/FR-903` (modified here), `verification/FR-901` and
`verification/FR-902`. Depends on `check-the-openspec-tree-in-thirty-seconds`
(lane `fast-openspec-check`, head `9d88a7007`, this branch's base: the
listing for `spec refs` and `scenario links`, `gates/FR-027` to `FR-029`).
Builds on, does not duplicate, `scan-the-repository-once-per-gate-run` (one
listing per gate run, which `listed/3` will serve; D5's object map rides on
the same listing). Reuses the ratchet of `budget-the-ratchets-with-headroom`
and `give-every-ratchet-an-owner-and-an-end` as `.gatehouse.exs` declares it
today.

### Options

One-way door: the scan cache is the hot loop under every scanning step of
every gate run, and a wrong hit there silently reports stale findings in
each of them. The rule and baseline of D1 and D2 are a two-way door,
reverted by one commit.

Criteria, in order: (1) never a wrong hit; (2) tracked files read on a warm,
unchanged tree; (3) lines added; (4) cost to undo.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A. Reuse: keep the object ids `fast-openspec-check`'s listing (`listed/3`, `ls-files --stage`) already prints, key `fetch/4` on them (D5) | 0 reads of unchanged files, 0 new git calls | one listing of 48,000 rows, parsed once per run | a filter attribute would make the blob differ from the work tree | about 40 |
| B. Key on `stat` (size, mtime, inode) as git's index does | one `File.stat` per file through the VM's one file server | 48,000 file server calls per run | a `cp -c -R` clone keeps mtimes; racy writes inside one second hit wrongly | about 50 |
| C. Keep the content hash, read in parallel tasks | 4,800 reads per run, spread over cores | 48,000 reads | none for correctness; at load 85 more tasks do not buy wall time | about 15 |
| Choice: A | as A | as A | no filter in `.gitattributes` today (Risks), and the equal-results assertion of task 3.3 | about 40 |

B fails criterion 1 on the worktree clones this repository makes every day,
and per-path `stat` already stalled a loaded suite (MEASURED 2026-11-15,
comment at `packages/gatehouse/lib/gatehouse/source_rules.ex:245`). C fails
criterion 2.

Switch if: a gate red traced to a stale cached result, or `scenario links`
above 5 s on a warm unchanged tree at load 50 or more after landing (task
3.4's measurement).

### Load and time budget

The rule parses each file of its globs once, cached through `lines/4`, as
every AST rule does: about 400 files, budget 1.5 s of CPU for the rule on a
cold cache and 0.2 s warm, timed in task 2.2 with
`mix gatehouse.step source_rules --all`. The base read is one `AtBase.tree/1`
call, shared with the baseline steps of the same run. The object map adds no
git call and one map of about 5,000 entries per run. `scenario links` on a
warm, unchanged tree: budget 3 s at load 50 or more, against 11.6 s
MEASURED 2026-11-17 at load about 85.

### Complexity

O(files x AST nodes) per run for the rule, about 400 files today; O(rows)
for the baseline, about 30. The cache: O(1) per fetch, O(listed files) once
per run to build the map.

### Resource bounds

The rule runs inside the existing rule process with its heap cap
(`verification/FR-904`); no new process. The object map is one ETS row in
the run's memo, about 5,000 entries of two binaries, under 1 MB, freed with
the memo. The tests' fixtures are under each test's tmp directory, about
2,000 directories, removed with it.

### Recursion and re-entry

n/a: the rule reads files and the base tree, and the cache reads one listing
the run already made; neither starts a gate, commit or hook.

### Failure and degraded mode

A file that does not parse yields no lines, as for every `ast/1` rule, so a
syntax error is the compiler's to report. No base tree: no new-row check,
the rest holds. A missing baseline file reads as no rows, so every
non-seam walk fails with its fix. A failed `git ls-files` falls back to
`find/1`, which yields no object ids, so every fetch takes the content path:
slower, never wrong.

### Security and tenancy

n/a: reads tracked source and git's index of this checkout only; no secret,
no network, no tenant data.

### Public interface

Changed: the `no_root_walk` finding text (now names `listed/3` and the
seam), read by agents at commit. New: `ops/baselines/root_walks.tsv`,
read by the rule and by bookkeeping. `fetch/4` and `listed/3` keep their
signatures; the cache's row shape under `_build/gatehouse_cache/` changes,
which no caller reads. No product runs this rule.

### Observability

The precommit verdict's `source_rules` row shows each red. Metrics: the
baseline's sum of counts and the `scenario links` step time of
`mix openspec.check --all` (proposal.md, Metric). An alarm is a gate red
from a disk walk that passed the rule, or a finding that differs between a
warm and a cold run of the same tree; either means a gap to close here.

### Second and third step

Next: pay down the baseline file by file, starting with the
gatehouse_openspec globs of `specs/**/*.md`, each a one-line move to
`listed/3`; then key the spec files `scenario links` reads whole on the
same object map. At 10x files the rule stays one AST pass per changed file,
and the cache one map lookup per unchanged file.

## Measurements (2026-11-17)

MEASURED 2026-11-17 on the Mac at a one-minute load of 31 to 36 (below the 50 the budget names):

- `mix gatehouse.step source_rules --all`: 139 s on the first run with the widened rule, 102 s on the second (warm scan cache). Baseline sum at the start: 44 walks in 36 files; 6 files sit in the `no_root_walk` seam (one fixed named directory, a non-git root or the home directory).
- `mix openspec.check --all`, warm cache, unchanged tree, three runs: load (1 min) 25.1 / 26.7 / 25.5 before each; total 29.4 s / 23.0 s / 40.5 s; `scenario links` 10.7 s / 5.9 s / 7.4 s.

Miss: `scenario links` is over the proposal's 3 s target and over its 5 s budget in all three runs. The runs were at load 25 to 38 on 14 cores, not 50 or more, so the figure mixes queueing with work; the object-id key (D5) removes the reads of unmodified files but this step's remaining time was not split further here. Switch if: a run on an idle machine still over 3 s takes the step's own profile as a follow-up change.
