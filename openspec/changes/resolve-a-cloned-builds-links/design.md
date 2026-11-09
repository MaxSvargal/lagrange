## Context

`Gatehouse.Handback` (`testing/FR-1034`) clones the lane's `_build/`
into `$TMPDIR/gatehouse-handback-N` and re-pointed only links that
expand into the throwaway tree's `deps/`. `gate-worker.sh`
(`testing/FR-1033`) clones `_build/` into `$TMPDIR/gatehouse-shadow-K`
once per checkout and re-pointed nothing. Both set `MIX_DEPS_PATH` to
the checkout's `deps/` for the
checks.

Mix writes a dependency link relative to the link. When `deps` is a
symlink, the relative path goes through its real path and leaves the
checkout. A Hex dependency that is not stale is not compiled again, so
Mix does not rewrite its links in the clone. A path dependency that is
recompiled, here `lagrange_engine`, then reads a missing header.

## Decisions

### D1. Re-point what dangles, at what the twin resolves to

For each symlink under the clone's `_build/*/lib/*/` that does not
resolve, take the same path under the checkout's `_build/`, resolve
its link there, and when that exists, replace the clone's link with
that absolute path. A link that resolves in the clone stays: it points
into the throwaway tree, whose sources are the ones being judged.

This covers both relative forms and any later one, and it changes
nothing a run could already read.

### D2. One rule, two copy sites

The hand-back is Elixir and the worker is a shell script that runs
before any `mix` in the shadow, whose first `mix` compiles the path
dependencies that need the links. So the rule lives in each, at its
copy site, with the same scenario shape for each.

### D3. The worker re-points on every judged commit

A shadow persists across commits, and existing shadows hold dangling
links today. Re-pointing after every checkout repairs them on their
next commit; the cost is one `lstat` per entry.

### D4. The throwaway tree gets a `deps` link, not an env

`ops` and `gatehouse` hold six readers of `<root>/deps`, among them
`packages compile alone` and the seeding of package builds. A link
from the throwaway tree's `deps` to the lane's `deps/` serves every
one of them. Setting `MIX_DEPS_PATH` for the checks served only the
root project's `mix`, so the hand-back drops it and clears any value
the caller set.

### D5. A partial copy's name is unique in the VM

`gettext` runs off the chain, beside `boundary.packages`, and both
seed the same packages through `Ops.Lanes.seed_builds/2` in one VM.
The partial copy took its name from the OS pid and the dependency, so
one seeding removed or renamed the other's half-written copy. A number
from `System.unique_integer/1` in the name keeps them apart; the
rename that lands second fails on the existing target and its copy is
removed, as for any copy that fails. The removal of a stale partial
before the copy goes, since no earlier run can hold the new name.

## Enforcement

`testing/FR-1173/S1` in
`packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs` and
`testing/FR-1173/S2` in `background_gate_test.exs` under
`packages/gatehouse_openspec/test/claude_plugin/`,
`testing/FR-1173/S3` in the hand-back's test file, and
`testing/FR-934/S3` in `ops/test/seed_builds_test.exs`, run by
`package_tests` and the `ops` suite.

## Risks

- A link whose twin also dangles stays dangling; the gate then fails as
  it would in the checkout, which is the verdict the lane should see.
- A `/deps/` ignore line does not match a link, so the throwaway
  tree of a lane whose git ignores only that form lists `deps` as
  untracked. This lane's `info/exclude` holds `/deps`, which does;
  a gate step that refuses untracked files would fail there.
