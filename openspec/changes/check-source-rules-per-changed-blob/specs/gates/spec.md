## ADDED Requirements

### Requirement: `gates/FR-071` - a per-file step checks only the files without a cached verdict

`source_rules`, `tree_guards` and `prompt_names` SHALL key each file's verdict by (blob sha, rule set hash, tool version), SHALL keep the verdicts in a cache in the git common dir shared by the worktrees of a repository, and SHALL check only the files whose key has no entry. The step verdict SHALL equal the verdict of a cold run over the same tree.

#### Scenario: a one-file change checks one file {#gates/FR-071/S1}
- **GIVEN** a warm cache and a commit that changes one file
- **WHEN** `precommit` runs `source_rules`
- **THEN** the step checks that file and no other, and its verdict equals the verdict of a cold run on the same tree

#### Scenario: a changed rule invalidates the step's entries {#gates/FR-071/S2}
- **GIVEN** a warm cache and a change to a rule module of `source_rules`
- **WHEN** `precommit` runs `source_rules`
- **THEN** every file is checked again

### Requirement: `gates/FR-072` - a whole-tree step reuses its pass when its inputs are unchanged

`registries` and `boundary.packages` SHALL key their pass by the blobs of the file globs they read. `gettext` SHALL extract only when a file with gettext calls changed. A change that touches none of the inputs SHALL reuse the pass.

#### Scenario: a change outside the inputs reuses the pass {#gates/FR-072/S1}
- **GIVEN** a pass of `registries` and a commit that touches no file it reads
- **WHEN** `precommit` runs
- **THEN** `registries` reuses the pass and does not read the tree

### Requirement: `gates/FR-073` - `prepush` runs these steps cold

`prepush` SHALL run the steps of `gates/FR-071` and `gates/FR-072` without the cache. A warm verdict that differs from the cold verdict of the same tree SHALL be recorded as a key defect.

#### Scenario: a stale cache cannot reach main {#gates/FR-073/S1}
- **GIVEN** a cache entry that gives green for a tree whose cold run is red
- **WHEN** `prepush` runs
- **THEN** the cold run is red, the push is refused and a key defect is recorded
