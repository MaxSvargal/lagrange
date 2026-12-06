## ADDED Requirements

### Requirement: `deployment/FR-2203` - the shim runs a lane push in the caller's worktree

The loop host's `mix` shim SHALL run `mix gatehouse.lane.push` on this host, in the caller's work tree, on the build a seat compiled for the same tree and env, as it runs `mix lagrange.loop`. No part of the command but the compile SHALL run on a seat.

#### Scenario: a lane on its branch pushes through the shim {#deployment/FR-2203/S1}
- **GIVEN** a worktree on branch `lane/x`, clean, with a green precommit verdict for its HEAD recorded by a seat, and a fake `server` remote
- **WHEN** `mix gatehouse.lane.push` runs through the shim
- **THEN** `server` holds `refs/heads/lane/x` at that HEAD, and no seat run was asked for anything but a build

#### Scenario: a detached worktree is still refused {#deployment/FR-2203/S2}
- **GIVEN** a worktree with a detached HEAD
- **WHEN** `mix gatehouse.lane.push` runs through the shim
- **THEN** it refuses with "is not a lane branch; nothing pushed" and `server` is unchanged
