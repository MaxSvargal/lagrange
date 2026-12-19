## ADDED Requirements

### Requirement: `coding-loop/FR-10237` - every tree copy asks for a clone first through one helper

A copy of a build or dependency tree (the lane's `_build` and `deps` at `gatehouse.lane.new`, a hand-back trial, a
commit gate's shadow, a task gate's snapshot, a repeat run's base worktree) SHALL go through
`Gatehouse.Clone.copy/3`, which asks `cp` for a clone first (`--reflink=auto` on Linux, `-c` on macOS) and, when that
`cp` fails, removes the partial target and makes a plain `cp -p -R` copy. The copy SHALL never fail over the clone.

#### Scenario: a task gate's snapshot asks for a clone first {#coding-loop/FR-10237/S1}
- **GIVEN** a worktree with a `_build` and a `cp` on `PATH` that logs its arguments
- **WHEN** a task gate takes its snapshot on Linux
- **THEN** the first `cp` call starts with `--reflink=auto -p -R` and carries no `-c`

#### Scenario: a refused clone ends as a plain copy {#coding-loop/FR-10237/S2}
- **GIVEN** a `cp` that refuses `-c` and `--reflink` after leaving a partial target
- **WHEN** `Gatehouse.Clone.copy/3` copies a tree
- **THEN** it returns status 0, the target holds the tree, and nothing of the partial target is left

### Requirement: `coding-loop/FR-10238` - the doctor names copies that are full copies

`mix lagrange.loop doctor` SHALL probe the loop root once per process with `cp --reflink=always` (`-c` on macOS) of a
scratch file there, and when it fails SHALL print `copies: warning: copies are full copies on FSTYPE (ROOT)`. The
finding SHALL refuse no loop start and leave no scratch file.

#### Scenario: a loop root without reflink is named {#coding-loop/FR-10238/S1}
- **GIVEN** a loop root where `cp --reflink=always` fails
- **WHEN** the start checks run with that root
- **THEN** `copies` is a warning naming "copies are full copies on" and the root, and no probe file is left

#### Scenario: a loop root that clones says nothing {#coding-loop/FR-10238/S2}
- **GIVEN** a loop root where `cp --reflink=always` succeeds
- **WHEN** the start checks run with that root
- **THEN** `copies` is ok
