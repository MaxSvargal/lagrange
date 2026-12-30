## MODIFIED Requirements

### Requirement: `verification/FR-9172` - one approval of several changes is one commit, checked in advance

`mix gatehouse.openspec.approve CHANGE... --commit` SHALL commit every named change it approves in one commit with one run of the commit's gate, and SHALL first commit the proposals of those changes that HEAD lacks. `--check` SHALL also make that commit on a throwaway clone with its hooks on, SHALL print what the gate refuses and exit non-zero, and SHALL leave the working tree, the index and the refs as they were. The hooks of that clone SHALL get the `deps` directory of the tree in `MIX_DEPS_PATH`, not the link the clone holds, and the shadow worktree of a commit gate SHALL get the directory such a link leads to. When the commit is refused, the command SHALL restore the files and the index it changed.

#### Scenario: a gate red for the want of all of them {#verification/FR-9172/S1}
- **GIVEN** three changes, a commit hook that is red until all three contracts are approved, and proposals not committed
- **WHEN** they are approved with `--commit`
- **THEN** one commit holds the three proposals, the next the three contracts, and the hook ran once for the approval

#### Scenario: the dry run names the commit's refusal {#verification/FR-9172/S2}
- **GIVEN** two changes each approvable alone and a commit hook that refuses them together
- **WHEN** they are approved with `--check`
- **THEN** the command exits non-zero with the hook's text

#### Scenario: the dry run leaves nothing {#verification/FR-9172/S3}
- **GIVEN** a working tree with an uncommitted proposal and a staged file
- **WHEN** `--check` ends, green or red
- **THEN** `git status` and `git for-each-ref` read as before

#### Scenario: a refused commit is undone {#verification/FR-9172/S4}
- **GIVEN** a commit hook that is red
- **WHEN** two changes are approved with `--commit`
- **THEN** both proposals are where they were, neither status changed, and a second run after the hook turns green approves both

#### Scenario: the rehearsal reads the dependencies of the tree {#verification/FR-9172/S5}
- **GIVEN** a project with a dependency that has a path dependency of its own, and a commit hook that loads the dependencies with `mix`
- **WHEN** a change is approved with `--check`
- **THEN** the hook passes on the clone, as it does in the tree

#### Scenario: the shadow worktree of a clone {#verification/FR-9172/S6}
- **GIVEN** a checkout whose `deps` is a link
- **WHEN** the commit gate prepares its shadow worktree
- **THEN** `MIX_DEPS_PATH` names the directory the link leads to
