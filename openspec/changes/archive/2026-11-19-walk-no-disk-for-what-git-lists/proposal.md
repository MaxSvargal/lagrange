## Why

Gate and openspec code keep recomputing what git already knows: which files
a tree holds, and whether a file changed since the last scan. The rule meant
to stop the first sees only one spelling: `verification/FR-903` fails a
`Path.wildcard` whose pattern starts with `**` (the `no_root_walk` rule at
`ops/lib/gates/source_rules/core.ex:38`). Three costs of 2026-11-17:

- `mix gatehouse.openspec.check` spent 78 s of its 228 s in `spec refs`,
  which called `Path.wildcard/1` once per glob ref on a pattern read from the
  specs, through a nested 754 MB worktree. The pattern is data, not a
  literal, so the rule's regex never saw it. Lane `fast-openspec-check`
  (`check-the-openspec-tree-in-thirty-seconds`, `gates/FR-027` to `FR-029`),
  this branch's base, fixed that call by matching against the git listing.
- Train 1117e's prepush went red on its first step, the worktree check
  (5389 ms over its 1000 ms budget), from a recursive
  `_build/*/lib/*/priv/**/*` glob in `built?/3`: the `**` is mid-pattern.
- After the listing fix, `scenario links` still takes 11.6 s of a 34 s
  `openspec.check` at load about 85 (MEASURED 2026-11-17 by lane
  `fast-openspec-check`, `docs/agents/measurements.md`), reading and hashing
  about 4,800 files. `Gatehouse.SourceCache.fetch/4`
  (`packages/gatehouse/lib/gatehouse/source_cache.ex:21`) reads and hashes
  every file before it looks at the cache (`:22`), so a warm run on an
  unchanged tree costs the same reads as a cold one. The listing it follows
  already ran `git ls-files --stage`
  (`packages/gatehouse/lib/gatehouse/source_rules.ex:233`), which prints each
  tracked file's object id, and dropped the ids.

62 files under `packages/gatehouse*/lib` call `Path.wildcard` today, 14 of
them with a `**`, and 31 lines call `File.ls`. Each is a walk whose cost
grows with whatever sits under its root: `_build`, `deps`, nested worktrees.
The fixes come one incident at a time, after a gate is already red.

## What Changes

- **`verification/FR-903` sees every walk** (modified). The rule also fails
  a wildcard with `**` anywhere in its pattern, a wildcard whose pattern is
  not a string literal, `:filelib.wildcard` and `:filelib.fold_files`, and a
  function that lists a directory with `File.ls`, `File.ls!` or
  `:file.list_dir` and calls itself. Its message names the fix: match the
  glob against `Gatehouse.SourceRules.listed/3`, the git listing every rule
  already shares, or list the file in the `no_root_walk` seam with its
  reason (a build directory, one fixed small directory).
- **A baseline that only shrinks.** The walks the widened rule finds today
  go in `ops/baselines/root_walks.tsv`, one row per file with its count of
  walks. A file over its row, a row over its file, and a row the base's
  baseline lacks each fail. The file sits under the `ops/baselines/*`
  ratchet `.gatehouse.exs` already declares, so a raised row needs its
  `# change:` tail (`verification/FR-1093`).
- **The hot steps never enter an ignored tree** (`verification/FR-1307`,
  added). `source_rules`, `registries` and `spec refs` each get a scenario
  over a fixture with a large ignored directory and a nested worktree,
  asserting the step lists no directory inside either.
- **The scan cache keys on git's object id** (`verification/FR-1308`,
  added). The run's listing keeps the object id `ls-files --stage` already
  prints for each tracked file git does not report modified, and
  `Gatehouse.SourceCache.fetch/4` looks a cached result up by that id
  before it reads the file. Modified, untracked and unlisted files keep the
  content hash. A cached run on an unchanged tree reads no tracked file.

## Non-Goals

- Rewriting the walks in the baseline. Each is paid down when its file is
  next touched for a reason of its own, or by a later change that names it.
- Changing what any step finds. A rule or cache fix keeps the findings byte
  for byte.
- A shared listing per gate run; `scan-the-repository-once-per-gate-run`
  owns that, and `listed/3` is the seam it will serve.
- Walks outside gate code (`packages/*/lib` of the runtime packages, tests).
- Reads outside `Gatehouse.SourceCache.fetch/4`, such as the spec files
  `scenario links` reads whole; they are about 300 files, not 4,800.
- A wall-time assertion in a test; a count of listings and reads is the
  oracle (design D3).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: modifies `verification/FR-903` (every walk spelling, the
  fix in the message, the shrinking baseline) and adds
  `verification/FR-1307` (the hot steps list no directory inside an ignored
  tree) and `verification/FR-1308` (the scan cache reads no unchanged
  tracked file).

## Metric

- Walks in gate code outside the seam: the baseline's sum of counts on the
  day task 2.2 writes it; target 0, read from `ops/baselines/root_walks.tsv`.
  Falsified by a landing that raises the sum.
- Gate red from a disk walk: 2 incidents on 2026-11-17; target 0 per month,
  read from the push and prepush verdicts.
- `scenario links` on a warm cache and unchanged tree: 11.6 s at load about
  85 (MEASURED 2026-11-17); target under 3 s at a load of 50 or more, read
  from the step's time in `mix openspec.check --all` (task 3.4). Falsified
  if it stays above 5 s.
- Lines added: about 50 of rule code, 40 of cache code, 40 of seam and
  baseline rows and 230 of tests, read from `git diff --stat` of the
  landing; budget 400.

## Impact

- ops: `Ops.Gates.SourceRules.Core` (the widened `no_root_walk` rule),
  `ops/seams.exs` (reasons for the legitimate walks), a new
  `ops/baselines/root_walks.tsv`.
- gatehouse: `Gatehouse.SourceRules` keeps the listing's object ids,
  `Gatehouse.SourceCache` looks results up by them; no public signature
  changes.
- gatehouse_openspec: tests only.
- Order: lands after `check-the-openspec-tree-in-thirty-seconds`, whose
  lane head `9d88a7007` this branch is cut from.
