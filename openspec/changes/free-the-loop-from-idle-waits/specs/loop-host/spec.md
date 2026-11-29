## ADDED Requirements

### Requirement: `deployment/FR-494` - a coder running as another account builds in its own build root

A coder turn that runs as another Unix account SHALL build with `MIX_BUILD_ROOT` set to `_build/as-USER` of its worktree, first copied from the worktree's `_build/dev` and `_build/test` when it has none. Switching a slot SHALL remove each build tree of the slot's `_build` (`ENV/lib/APP`, else `ENV/DIR` or the file) that holds a file another account owns, and SHALL keep the `_build/as-*` roots.

#### Scenario: a coder as another account builds in its own root {#deployment/FR-494/S1}
- **GIVEN** a worktree with a `_build/test` the runner compiled
- **WHEN** a coder turn runs as another account, twice
- **THEN** both turns see `MIX_BUILD_ROOT` at `_build/as-USER`, seeded from `_build/test` once and not overwritten after

#### Scenario: another account's build trees leave the slot {#deployment/FR-494/S2}
- **GIVEN** a slot whose `_build/test/lib/gatehouse` and `_build/test/consolidated` hold files another account owns, and a `_build/as-dev2` root
- **WHEN** the slot is switched
- **THEN** those two trees are removed and `_build/as-dev2` stays
