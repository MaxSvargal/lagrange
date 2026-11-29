## ADDED Requirements

### Requirement: `coding-loop/FR-669` - a merge commit names the lane's own changes to the rehearsal step

During a merge, when `MERGE_HEAD` resolves, the `loop.rehearsal` step at
`precommit` (`coding-loop/FR-246`, `coding-loop/FR-360`) SHALL name a
change for a tracked path of its directory only when the working tree's
version of that path differs from both `HEAD` and `MERGE_HEAD`. A path
whose working version is `MERGE_HEAD`'s SHALL name no change. An untracked
path SHALL name its change as outside a merge. When no path names a
change, the step SHALL name the changes the `Change:` trailers of the
range from the fork name, as outside a merge. Outside a merge the names
SHALL stay those of every path `git diff --name-only HEAD` lists.

#### Scenario: a clean merge of main names the lane's change, not main's {#coding-loop/FR-669/S1}
- **GIVEN** a lane whose commit with trailer `Change: c` changes `runner.ex`, a main that changed `openspec/changes/m/tasks.md` since the fork, both `c` and `m` holding a `rehearsal.txt` of another tree, and `git merge --no-commit main` applied with no conflict
- **WHEN** the `loop.rehearsal` step runs at `precommit`
- **THEN** it fails naming `mix lagrange.loop rehearse c` and does not name `m`

#### Scenario: a path the merge changed by hand names its change {#coding-loop/FR-669/S2}
- **GIVEN** the same merge, with `openspec/changes/m/tasks.md` then edited in the working tree to differ from both `HEAD` and `MERGE_HEAD`
- **WHEN** the step runs at `precommit`
- **THEN** it fails naming `mix lagrange.loop rehearse m`
