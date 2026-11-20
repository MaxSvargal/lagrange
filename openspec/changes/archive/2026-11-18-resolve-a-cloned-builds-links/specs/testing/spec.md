## ADDED Requirements

### Requirement: `testing/FR-1175` - a cloned build's links resolve as in the checkout

When the hand-back of `testing/FR-1034` or the background commit gate
of `testing/FR-1033` clones a checkout's `_build/` into a throwaway
worktree, each symlink under the clone's `_build/*/lib/*/` that does
not resolve there SHALL be replaced by the absolute path its twin in
the checkout's `_build/` resolves to, before any gate command runs. A
link that resolves in the throwaway worktree SHALL be kept. The
background gate SHALL apply this on every commit it judges, also in a
shadow kept from an earlier commit. The hand-back SHALL also give the
throwaway worktree a `deps` link to the lane's `deps/`, so a gate that
reads `deps/` under the tree's root reads the lane's.

#### Scenario: a link through a linked deps/ resolves in the hand-back {#testing/FR-1175/S1}
- **GIVEN** a lane whose `deps` is a symlink to a directory outside it, a `_build` link to a dependency's `include/` relative through that directory, and a path dependency's `priv/` link into the lane's sources, with a file under `priv/` only the base has
- **WHEN** the lane is handed back with checks that read both links
- **THEN** the dependency's header is read, the `priv/` link reads the merged tree's file, and the hand-back passes

#### Scenario: the shadow's links resolve, also when the shadow is kept {#testing/FR-1175/S2}
- **GIVEN** a checkout nested one level deeper than the shadow, whose `_build` holds a link out through a linked `deps/` and a link into its own `deps/`
- **WHEN** a commit is judged, a link of the kept shadow is broken, and a second commit is judged
- **THEN** both verdicts are `ok`

#### Scenario: a check reads the tree's own deps/ {#testing/FR-1175/S3}
- **GIVEN** a lane with a `deps/` directory its git ignores
- **WHEN** the lane is handed back with a check that reads a file under `deps/` relative to the merged tree's root
- **THEN** the file is read and the hand-back passes

## MODIFIED Requirements

### Requirement: `testing/FR-934` — a seeded build is finished and whole

The lane runner SHALL seed a package's test build only from a dependency build that holds its `ebin/<dep>.app`. A copy SHALL land whole or not at all. A copy that fails SHALL NOT fail the step, and SHALL leave the package to compile that dependency. Two seedings of one package that run at once, in one process or in two, SHALL each return, and the package SHALL hold one whole copy.

#### Scenario: a build another step is still compiling {#testing/FR-934/S1}
- **WHEN** the only source for a dependency has `ebin` but no `.app` yet
- **THEN** seeding leaves the package without that dependency's build

#### Scenario: a copy that fails {#testing/FR-934/S2}
- **WHEN** a file of the source cannot be read during the copy
- **THEN** seeding returns, and the package's build holds neither the dependency nor a partial copy

#### Scenario: two seedings of one package at once {#testing/FR-934/S3}
- **WHEN** four tasks of one VM seed the same package from the same source at once
- **THEN** each returns `:ok`, and the package holds the dependency's build whole and no partial copy
