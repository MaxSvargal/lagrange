## ADDED Requirements

### Requirement: `coding-loop/FR-414` - the runner asks git for a worktree's directories once

The runner SHALL ask `git` for a worktree's git directory, common directory
and index path once, and answer later lookups of the same worktree without
starting `git`.

#### Scenario: one lookup per worktree {#coding-loop/FR-414/S1}
- **GIVEN** a worktree and a `git` on the PATH that counts its calls
- **WHEN** the runner takes five snapshots of it
- **THEN** `rev-parse --git-path` ran once

### Requirement: `coding-loop/FR-415` - a snapshot of an unmoved worktree is reused

Two snapshots of one worktree with no write to it between them SHALL start
`git` for the first only, and a write between them SHALL make the second a full
snapshot returning the new tree.

#### Scenario: no move, no spawn {#coding-loop/FR-415/S1}
- **GIVEN** a snapshot of a worktree taken more than one second ago
- **WHEN** a second snapshot is taken and nothing was written
- **THEN** it returns the same tree and starts no `git`

#### Scenario: a write is seen {#coding-loop/FR-415/S2}
- **GIVEN** the state of S1
- **WHEN** a file is written, even to the same size and content length, and a snapshot is taken
- **THEN** the tree is the one `git write-tree` gives for the new content
