## ADDED Requirements

### Requirement: `testing/FR-12280` - a step of the commit gate sees no variable of the hook

Before it starts the first step of a tree, in the checkout or in the shadow worktree (`testing/FR-1344`), the commit
gate SHALL remove from its environment every variable git sets for a hook: the author and the committer
(`GIT_AUTHOR_*`, `GIT_COMMITTER_*`), `GIT_EDITOR`, `GIT_REFLOG_ACTION`, `GIT_CONFIG_PARAMETERS`, `GIT_EXEC_PATH` and
those that name a repository. The commit it makes of the staged tree for a check host or a shadow worktree SHALL still
carry the author git named.

#### Scenario: a step in the checkout {#testing/FR-12280/S1}
- **GIVEN** a gated fixture checkout with every change staged
- **WHEN** `git commit` runs with an author given by `-c`
- **THEN** a command its step starts sees no `GIT_` variable but those the caller of `git commit` had set

#### Scenario: a step in the shadow worktree {#testing/FR-12280/S2}
- **GIVEN** the same checkout with an unstaged edit
- **WHEN** `git commit` runs with an author given by `-c`
- **THEN** the step's command sees no such variable either, and the commit the shadow worktree is checked out at names that author
