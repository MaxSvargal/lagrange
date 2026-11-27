## ADDED Requirements

### Requirement: `testing/FR-1507` - a new worktree starts from a clone of the main checkout's builds

In a linked worktree, before its first `mix` step, the plugin's
`SessionStart` hook SHALL clone each of `deps`, `_build` and the
`node_modules` beside each tracked `package.json` that the worktree does not
hold and the main checkout does, copy-on-write where the disk allows (`cp -c`,
then `cp --reflink=auto`, then a plain copy), and SHALL leave the main
checkout unchanged. A cloned `_build` SHALL hold neither the main checkout's
prepare stamp nor its `compile.erlang` manifests. The hook's context SHALL
name each directory cloned. A directory the worktree already holds SHALL be
left as it is.

#### Scenario: a bare worktree is seeded from the main checkout {#testing/FR-1507/S1}
- **GIVEN** a main checkout holding `deps`, `_build` with a prepare stamp and a `compile.erlang` manifest, and `assets/node_modules` beside a tracked `assets/package.json`, and a linked worktree holding none of them, and a `mix` stub
- **WHEN** a session opens in the worktree
- **THEN** the worktree holds the three directories with the main checkout's files, its `_build` holds no prepare stamp and no `compile.erlang` until the steps run, the main checkout is unchanged, and the context names each clone

#### Scenario: a worktree's own directory is kept {#testing/FR-1507/S2}
- **GIVEN** a linked worktree that already holds a `deps` of its own
- **WHEN** a session opens in it
- **THEN** its `deps` holds only its own files
