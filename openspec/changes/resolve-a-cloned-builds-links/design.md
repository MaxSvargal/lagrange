## Context

`Gatehouse.Handback` (`testing/FR-1034`) clones the lane's `_build/`
into `$TMPDIR/gatehouse-handback-N` and re-pointed only links that
expand into the throwaway tree's `deps/`. `gate-worker.sh`
(`testing/FR-1033`) clones `_build/` into `$TMPDIR/gatehouse-shadow-K`
once per checkout and re-pointed nothing. Both set `MIX_DEPS_PATH` to
the checkout's `deps/`.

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

## Enforcement

`testing/FR-1173/S1` in
`packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs` and
`testing/FR-1173/S2` in `background_gate_test.exs` under
`packages/gatehouse_openspec/test/claude_plugin/`, run by
`package_tests`.

## Risks

- A link whose twin also dangles stays dangling; the gate then fails as
  it would in the checkout, which is the verdict the lane should see.
