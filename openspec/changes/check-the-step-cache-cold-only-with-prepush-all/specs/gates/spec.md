## MODIFIED Requirements

### Requirement: `gates/FR-071` - a rule that judges one file alone checks only the files without a cached verdict

Each `source_rules` rule SHALL declare whether it judges a file alone. For the rules that do, `source_rules` SHALL key each file's verdict by (blob sha, rule set hash, tool version), SHALL keep the verdicts in a cache in the git common dir shared by the worktrees of a repository, and SHALL check only the files whose key has no entry. The other rules, `prompt_names` and `tree_guards` SHALL keep their step keys. The step verdict SHALL equal the verdict of a cold run over the same tree.

#### Scenario: a one-file change checks one file {#gates/FR-071/S1}
- **GIVEN** a warm cache and a commit that changes one file
- **WHEN** `precommit` runs `source_rules`
- **THEN** the per-file rules check that file and no other, and the verdict equals the verdict of a cold run on the same tree

#### Scenario: a changed rule invalidates the step's entries {#gates/FR-071/S2}
- **GIVEN** a warm cache and a change to a rule module of `source_rules`
- **WHEN** `precommit` runs `source_rules`
- **THEN** every file is checked again

#### Scenario: a whole-tree rule is not cached per blob {#gates/FR-071/S3}
- **GIVEN** a warm cache and a commit that deletes a file another, unchanged file names
- **WHEN** `precommit` runs `source_rules` and `prompt_names`
- **THEN** the unchanged file's finding is reported, as in a cold run

### Requirement: `gates/FR-073` - `mix prepush --all` runs these steps cold

`prepush` SHALL reuse held passes as `testing/FR-1345` says. `mix prepush --all` SHALL run the steps of `gates/FR-071` and `gates/FR-072` without the cache. A key that held a pass for a tree whose cold run is red SHALL be dropped and recorded as a key defect.

#### Scenario: a stale cache is caught by the cold run {#gates/FR-073/S1}
- **GIVEN** a cache entry that gives green for a tree whose cold run is red
- **WHEN** `mix prepush --all` runs
- **THEN** the cold run is red, the entry is dropped and a key defect is recorded
