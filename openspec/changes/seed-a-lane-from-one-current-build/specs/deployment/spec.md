## ADDED Requirements

### Requirement: `deployment/FR-9345` - a coder's build root holding another account's files is copied again

A turn run as another account (`deployment/FR-494`) SHALL copy its `_build/as-USER/ENV` again from the worktree's `_build/ENV` when any path in it is owned by another account, even when its seed matches `mix.lock`; when such a path is still there after the copy, the turn SHALL name it on stderr with "not owner" instead of leaving every mix call to fail on it.

#### Scenario: a root of the coder's name holding another account's files is made again {#deployment/FR-9345/S1}
- **GIVEN** a worktree whose `_build/as-USER/test` was seeded with the current `mix.lock` and holds a file another account owns
- **WHEN** a turn as USER starts
- **THEN** that root holds the worktree's `_build/test` content again
