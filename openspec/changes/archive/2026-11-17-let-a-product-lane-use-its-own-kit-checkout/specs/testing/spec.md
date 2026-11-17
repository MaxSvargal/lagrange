## ADDED Requirements

### Requirement: `testing/FR-1307` - a session never builds through a link to another checkout

Before its first `mix` step, the plugin's `SessionStart` hook SHALL
replace each of the checkout's `deps` and `_build` that is a symbolic
link by a copy of the directory the link resolves to, copy-on-write where
the disk allows, and SHALL leave that directory unchanged. A link whose
target does not exist SHALL be removed, and the step then starts from an
empty directory. The hook's context SHALL name each link it replaced and
its target.

#### Scenario: a linked _build is copied, its target untouched {#testing/FR-1307/S1}
- **GIVEN** a linked worktree whose `_build` is a symbolic link to the main checkout's `_build`, which holds a marker file, and a `mix` stub that writes a file into `_build/` on `compile`
- **WHEN** a session opens in the worktree
- **THEN** the worktree's `_build` is a directory holding the marker and the stub's file, the main checkout's `_build` holds the marker and not the stub's file, and the context names the link and its target

#### Scenario: a dangling link starts empty {#testing/FR-1307/S2}
- **GIVEN** a worktree whose `_build` links to a path that does not exist
- **WHEN** a session opens in it
- **THEN** `_build` is a directory of the worktree's own and the steps ran
