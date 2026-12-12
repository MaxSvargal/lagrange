## ADDED Requirements

### Requirement: `coding-loop/FR-2690` - a gettext catalog merges by entry

The `po` merge driver SHALL merge a gettext catalog by entry, keyed by `msgctxt` and `msgid`: an entry only one
side added, changed or removed SHALL take that side, an entry both sides changed alike SHALL be kept once, and an
entry both sides changed differently SHALL stay marked with conflict markers, failing the merge. The output SHALL
be sorted by `msgid`, the header first. A side that does not parse as a catalog SHALL take git's text merge.
`Gatehouse.MergeDrivers.config/1` SHALL register the driver and `mix gatehouse.install` SHALL write the
`.gitattributes` line `priv/gettext/**/*.po merge=po`.

#### Scenario: entries each side touched alone {#coding-loop/FR-2690/S1}
- **GIVEN** a catalog where one branch translates `Open` and adds `Close`, and the other translates `Save` and adds `Add`
- **WHEN** they merge
- **THEN** no conflict remains and the catalog holds the four entries, translated, in the order `Add`, `Close`, `Open`, `Save`

#### Scenario: one msgid translated two ways {#coding-loop/FR-2690/S2}
- **GIVEN** two branches that translate `Save` differently, and one that also translates `Open`
- **WHEN** they merge
- **THEN** the merge fails, `Save` stands between conflict markers with both translations, and `Open` is merged

#### Scenario: the same change on both sides {#coding-loop/FR-2690/S3}
- **GIVEN** two branches that translate `Save` alike, and one that adds `Save` under `msgctxt "menu"`
- **WHEN** they merge
- **THEN** `Save` is kept once and the `menu` entry is a separate entry after it

### Requirement: `coding-loop/FR-2691` - a product names the writer of its generated files

`merge_writers:` in `.gatehouse.exs` SHALL list `{glob, mix task arguments}` pairs. When the landing regenerates the
files declared `merge=regenerate` that changed in a merge, a file with no built-in writer SHALL be written by the
task of the first glob that matches its path, each task run once in the merged tree; their output SHALL be
committed in the merge. A file no glob matches, or a task that exits non-zero, SHALL fail the regeneration naming
it.

#### Scenario: a generated file both sides changed {#coding-loop/FR-2691/S1}
- **GIVEN** `merge_writers: [{"gen.txt", TASK}]` where TASK writes `gen.txt` from the `src/*.txt` files, and two branches that each add a source and rewrite `gen.txt`
- **WHEN** they merge and the landing regenerates
- **THEN** `gen.txt` is TASK's output on the merged tree, the merge commit holds it and the tree is clean

#### Scenario: a writer that fails {#coding-loop/FR-2691/S2}
- **GIVEN** a `merge_writers:` task that exits 3
- **WHEN** the landing regenerates its file
- **THEN** it fails naming the task and its exit status

### Requirement: `coding-loop/FR-2692` - every checkout the loop and the lane gate make merges with the drivers

Each worktree or slot that `Lagrange.Loop.Worktree` places SHALL have the merge drivers of
`Gatehouse.MergeDrivers.config/1` registered in its repository, writing only the keys that differ. The loop host
role SHALL register them in every lane-gate seat clone: the first clone by `mix gatehouse.merge_driver`, each
other seat by a copy of the first clone's `merge.*` keys; a held first seat is left to its run.

#### Scenario: a fresh run worktree {#coding-loop/FR-2692/S1}
- **WHEN** the loop places a fresh worktree with `prepare: false`
- **THEN** `git config merge.tasks.driver` in it names `priv/tasks_merge.exs %O %A %B %P %L` and `merge.po.driver` names `priv/po_merge.exs`

#### Scenario: the lane-gate seat clones {#coding-loop/FR-2692/S2}
- **GIVEN** three seat clones whose first has a work tree
- **WHEN** the role's registration runs, and runs again
- **THEN** each clone holds the first clone's `merge.tasks.driver` and `merge.po.driver`, and the second run changes nothing
