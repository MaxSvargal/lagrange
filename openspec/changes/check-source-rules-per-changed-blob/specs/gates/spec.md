## ADDED Requirements

### Requirement: `gates/FR-071` - a source scan matches only the files without a cached scan

The matcher lines of a source rule, and any source scan whose result is a function of one file's bytes, SHALL be cached by (blob sha, rule set hash, tool version) in a cache in the git common dir shared by the worktrees of a repository, and a run SHALL match only the files whose key has no entry. Each rule SHALL compute its verdict from those lines on every run, so the step verdict equals the verdict of a cold run over the same tree. `tree_guards` and `prompt_names` keep their step keys (`testing/FR-1119`, `testing/FR-1343`).

#### Scenario: a one-file change checks one file {#gates/FR-071/S1}
- **GIVEN** a warm cache and a commit that changes one file
- **WHEN** `precommit` runs `source_rules`
- **THEN** the step matches that file's bytes and no other file's, and its verdict equals the verdict of a cold run on the same tree

#### Scenario: a changed rule invalidates the step's entries {#gates/FR-071/S2}
- **GIVEN** a warm cache and a change to a rule module of `source_rules`
- **WHEN** `precommit` runs `source_rules`
- **THEN** every file is matched again

### Requirement: `gates/FR-072` - a whole-tree step reuses its pass when its inputs are unchanged

`registries` and `boundary.packages` SHALL key their pass by the blobs of the file globs they read, and `gettext` by the blobs of its package's sources and catalogue. A change that touches none of the inputs SHALL reuse the pass.

#### Scenario: a change outside the inputs reuses the pass {#gates/FR-072/S1}
- **GIVEN** a pass of `registries` and a commit that touches no file it reads
- **WHEN** `precommit` runs
- **THEN** `registries` reuses the pass and does not read the tree

### Requirement: `gates/FR-073` - `mix prepush --all` runs these steps cold

`mix prepush --all` SHALL run every step of `gates/FR-071` and `gates/FR-072` without a held pass or a cached scan, and a step it fails whose key held a pass SHALL be recorded as a key defect and its pass dropped.

#### Scenario: a stale cache cannot reach main {#gates/FR-073/S1}
- **GIVEN** a cache entry that gives green for a tree whose cold run is red
- **WHEN** `mix prepush --all` runs
- **THEN** the cold run is red, the held pass is dropped and a key defect is recorded
