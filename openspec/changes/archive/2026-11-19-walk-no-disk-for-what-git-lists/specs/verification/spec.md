## MODIFIED Requirements

### Requirement: `verification/FR-903` — gate and rule code walks no tree from the root

A source rule SHALL fail on each disk walk in gate or rule code (the
`gatehouse*` packages and `ops/lib`): a `Path.wildcard` or
`Gatehouse.RawFile.wildcard`, called or piped, whose pattern holds `**`
anywhere or holds no string literal; a `:filelib.wildcard` or
`:filelib.fold_files`; and a function that lists a directory with `File.ls`,
`File.ls!` or `:file.list_dir` and calls itself. A walk SHALL pass when the
`no_root_walk` seam lists its file with a reason, or when the `root_walks`
baseline under `ops/baselines/` holds its file with a count at least the
file's walks. Each finding SHALL name the file, the line, and the fix: match
the glob against `Gatehouse.SourceRules.listed/3`, or list the file in the
seam with its reason. A baseline row above its file's count, a row whose
file holds no walk, and a row the base's copy of the baseline lacks while
the base holds that copy SHALL each fail, naming the row.

#### Scenario: a root-wide wildcard is named {#verification/FR-903/S1}
- **WHEN** rule code calls `Path.wildcard(Path.join(root, "**/*.ex"))`
- **THEN** the rule names that file and line

#### Scenario: a deep or data-driven wildcard is named with its fix {#verification/FR-903/S2}
- **GIVEN** rule code that calls `Path.wildcard(Path.join(root, "_build/*/lib/*/priv/**/*"))` on one line and `root |> Path.join(ref) |> Path.wildcard()` on another
- **WHEN** the rule runs
- **THEN** it names both lines, and each message names `Gatehouse.SourceRules.listed/3` and the `no_root_walk` seam

#### Scenario: a bounded literal and a flat listing pass {#verification/FR-903/S3}
- **GIVEN** rule code that calls `Path.wildcard(Path.join(root, "packages/*/mix.exs"))` and, in a function that does not call itself, `File.ls!(dir)`
- **WHEN** the rule runs
- **THEN** it names neither

#### Scenario: a recursive listing is named {#verification/FR-903/S4}
- **GIVEN** rule code holding `defp walk(dir)` that calls `File.ls!(dir)` and `walk/1` on each entry, and a call to `:filelib.fold_files/5`
- **WHEN** the rule runs
- **THEN** it names the line of `defp walk` and the line of the `:filelib` call

#### Scenario: the baseline holds today's walks and only shrinks {#verification/FR-903/S5}
- **GIVEN** a file with two walks, a base whose baseline holds that file at `2`, and the lane's baseline in four variants: the row at `2`, at `1`, at `3`, and at `2` with a second row for a file the base's baseline lacks
- **WHEN** the rule runs over each variant
- **THEN** the first passes, the second names the file's walk lines, the third names the row as above its count, and the fourth names the new row

## ADDED Requirements

### Requirement: `verification/FR-1307` - a hot gate step lists no directory inside an ignored tree

The `source_rules`, `registries` and `spec refs` steps SHALL each list no
directory inside a directory that git ignores in the tree they check, so
their file-system work does not grow with what that directory holds, and
SHALL report the same findings as on the same tree without the ignored
directories.

#### Scenario: source rules skip a large ignored tree {#verification/FR-1307/S1}
- **GIVEN** a fixture checkout with tracked `.ex` sources under `packages/`, an ignored `_build/` holding 2,000 nested directories of `.ex` files, and an ignored nested worktree under `.claude/` holding a copy of the tracked tree
- **WHEN** the `source_rules` step runs over it with a rule globbing `packages/**/*.ex` and `**/*.ex`, its directory listings traced
- **THEN** no traced listing is inside `_build/` or the nested worktree, and its findings equal those over the same checkout without the two directories

#### Scenario: registries skip a large ignored tree {#verification/FR-1307/S2}
- **GIVEN** the fixture of S1 with a registry setting whose roots glob `packages/*`
- **WHEN** the `registries` step runs over it, its directory listings traced
- **THEN** no traced listing is inside `_build/` or the nested worktree, and its findings equal those without the two directories

#### Scenario: spec refs skip a large ignored tree {#verification/FR-1307/S3}
- **GIVEN** the fixture of S1 with a living spec naming the glob refs `**/*.ex` and `packages/*/lib/**/*.ex`
- **WHEN** the `spec refs` step runs over it, its directory listings traced
- **THEN** no traced listing is inside `_build/` or the nested worktree, and neither ref is a finding

### Requirement: `verification/FR-1308` - the scan cache reads no tracked file git reports unchanged

`Gatehouse.SourceCache.fetch/4` SHALL look a file's cached result up by the
object id the run's git listing gives for it when git lists the file as
tracked and not modified, and SHALL read the file only when no result is
cached under that id. A modified, untracked or unlisted file, or a run
outside a git checkout, SHALL be read and keyed by its content hash as
before. A result SHALL equal the result a fresh scan of the file's current
content gives.

#### Scenario: a cached run on an unchanged tree reads no tracked file {#verification/FR-1308/S1}
- **GIVEN** a fixture checkout of 50 tracked `.ex` files whose scan results a first run cached, then one tracked file edited and not staged, and one untracked file added
- **WHEN** a second run scans every file, its file reads traced
- **THEN** it reads the edited and the untracked file only, and its results equal those of a run with an empty cache
