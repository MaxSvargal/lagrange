## ADDED Requirements

### Requirement: `testing/FR-1173` - a cloned build's links resolve as in the checkout

When the hand-back of `testing/FR-1034` or the background commit gate
of `testing/FR-1033` clones a checkout's `_build/` into a throwaway
worktree, each symlink under the clone's `_build/*/lib/*/` that does
not resolve there SHALL be replaced by the absolute path its twin in
the checkout's `_build/` resolves to, before any gate command runs. A
link that resolves in the throwaway worktree SHALL be kept. The
background gate SHALL apply this on every commit it judges, also in a
shadow kept from an earlier commit.

#### Scenario: a link through a linked deps/ resolves in the hand-back {#testing/FR-1173/S1}
- **GIVEN** a lane whose `deps` is a symlink to a directory outside it, a `_build` link to a dependency's `include/` relative through that directory, and a path dependency's `priv/` link into the lane's sources, with a file under `priv/` only the base has
- **WHEN** the lane is handed back with checks that read both links
- **THEN** the dependency's header is read, the `priv/` link reads the merged tree's file, and the hand-back passes

#### Scenario: the shadow's links resolve, also when the shadow is kept {#testing/FR-1173/S2}
- **GIVEN** a checkout nested one level deeper than the shadow, whose `_build` holds a link out through a linked `deps/` and a link into its own `deps/`
- **WHEN** a commit is judged, a link of the kept shadow is broken, and a second commit is judged
- **THEN** both verdicts are `ok`
