## RENAMED Requirements

- FROM: `### Requirement: `coding-loop/FR-403` - every start path refuses a lane whose claim overlaps a live one`
- TO: `### Requirement: `coding-loop/FR-403` - every start path takes a change whatever claims its work overlaps`

## MODIFIED Requirements

### Requirement: `coding-loop/FR-364` - rule-shaped asks are answered by the platform

A base-conflict ask SHALL be answered by the platform when every conflicted
path has a merge driver declared in `.gitattributes` or a writer that
regenerates it, or is a lock file that the base changed and the branch did
not: the platform SHALL merge the base into the branch in a throwaway
worktree with those drivers and writers (taking the base's lock file and
refetching dependencies), run the product's commit gate there, and on a
green gate answer the run with the merge commit. A gate that fails, or any
other conflicted path, SHALL leave the ask for its addressee with the
attempt named. Every rule answer SHALL append an audit row naming the rule,
the paths and the merge commit. A base merge whose every conflicted path the
merged tree ignores (build output such as a package's `_build`) SHALL drop
those paths from the index and merge at once in the run, with no ask.

#### Scenario: append-only paths {#coding-loop/FR-364/S1}
- **GIVEN** a base-conflict ask on `docs/measurements.md` and a `CHANGELOG.md`, both with `merge=union`
- **WHEN** the platform reads the ask
- **THEN** it merges, the gate is green, the run is answered with the merge commit, and an audit row names the union rule

#### Scenario: a moved dependency pin {#coding-loop/FR-364/S2}
- **GIVEN** a base-conflict ask only in `mix.lock`, which the base changed and the branch did not
- **WHEN** the platform reads the ask
- **THEN** the merge takes the base's lock, dependencies are refetched, and the run is answered when the gate is green

#### Scenario: a code conflict stays {#coding-loop/FR-364/S3}
- **GIVEN** a base-conflict ask on `lib/lagrange/loop/runner.ex` and `docs/measurements.md`
- **WHEN** the platform reads the ask
- **THEN** it answers nothing, and the item says no rule covers `runner.ex`

#### Scenario: a red gate after a rule merge {#coding-loop/FR-364/S4}
- **GIVEN** a union-only conflict whose merged tree fails the commit gate
- **WHEN** the gate ends
- **THEN** the ask stays open, the item names the merge attempt and the failed step, and the branch is unchanged

#### Scenario: ignored build output {#coding-loop/FR-364/S5}
- **GIVEN** a branch that edited a gitignored build file and a base that stopped tracking it
- **WHEN** the runner merges the base before the next task
- **THEN** the merge drops the file from the index, no ask opens, and the task runs

### Requirement: `coding-loop/FR-403` - every start path takes a change whatever claims its work overlaps

The loop's watch, `mix lagrange.loop claim CHANGE` and the lane start
command SHALL refuse a start only when another holder claims the same
change (`coding-loop/FR-241`). A claim SHALL hold no lock: a change whose
paths, resources or requirements overlap a live claim on another change
SHALL start, and the overlapping work SHALL merge at the serial landing,
which merges main into the branch.

#### Scenario: a second lane on one requirement {#coding-loop/FR-403/S1}
- **GIVEN** a live claim of change A by `lane/a` on host `laptop`, and a change B that modifies the same requirement
- **WHEN** `mix lagrange.loop claim B` runs, or the lane start command claims B
- **THEN** B is claimed

#### Scenario: the watch waits {#coding-loop/FR-403/S2}
- **GIVEN** two approved changes whose contracts modify one resource and whose tasks name one path, and a live claim on a third change that modifies the same requirement
- **WHEN** the watch ticks
- **THEN** both changes start in that tick and neither waits on a lock; the watch waits only for a change another holder claims by name (`coding-loop/FR-241/S1`)

#### Scenario: a lapsed claim does not refuse {#coding-loop/FR-403/S3}
- **GIVEN** A's claim lapsed
- **WHEN** `mix lagrange.loop claim B` runs
- **THEN** B is claimed

## REMOVED Requirements

### Requirement: `coding-loop/FR-402` - a lane's claim is derived from its change

**Reason**: owner 2026-12-22, "Зачем держать блокировки файлов вообще? Убери это! Просто мержим в поездах." A derived `path:` or `req:` lock kept every overlapping change from starting while its holder waited on an ask.

**Migration**: none; overlapping work merges at the serial landing (`coding-loop/FR-403`).
