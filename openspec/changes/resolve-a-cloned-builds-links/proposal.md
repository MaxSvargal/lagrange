## Why

`mix gatehouse.handback` and the background commit gate's worker both
run the gate in a throwaway worktree under the temp directory, with a
copy-on-write clone of the checkout's `_build/` (`testing/FR-1034`,
`testing/FR-1033`). Mix links a dependency's `priv/`, `include/` or
`src/` from `_build/<env>/lib/<app>` by a path relative to the link.
In the clone those links dangle:

- `../../../../deps/<app>/include` points at the throwaway tree's own
  `deps/`, which it lacks. The hand-back re-pointed this form; the
  worker re-pointed nothing.
- A lane whose `deps` is a symlink to a shared directory gets the link
  through the real path,
  `../../../../../../lagrange/deps/<app>/include`,
  which leaves the checkout and resolves nowhere from the temp
  directory. The hand-back did not re-point this form.

When the gate recompiles `lagrange_engine`, `Record.extract/2` with
`from_lib:` in `lib/lagrange/tracing/egress.ex` and `sampler.ex` reads
`_build/<env>/lib/opentelemetry/include/otel_span.hrl` through such a
link and the compile fails with `:enoent`.

MEASURED 2026-11-09: every one of the 14 `gatehouse-shadow-*`
worktrees under the temp directory held dangling links, both forms,
among them `opentelemetry_api/include`. The verdict record held 16
failed `precommit` rows and 5 failed `handback` rows on 2026-11-08
and 2026-11-09 naming `lagrange_engine`, `egress.ex` or `sampler.ex`;
9 of the 16 precommit rows judged commits that touched only
`openspec/`.

A clone of this lane's `_build/` into a worktree under the temp
directory, with `egress.ex` touched, failed `mix compile` with that
error in a lone run, and passed once its links were re-pointed. The
failure follows the recompile; it needs no race on the shared
`deps/`.

Two more faults showed once the links resolved. MEASURED 2026-11-09:
the hand-back of this lane failed `packages compile alone` on
`lagrange_engine`. The step runs with `MIX_DEPS_PATH` set to `deps/`
under the tree's root, and the throwaway tree has no `deps/`; the same
compile with that path missing prints "Unchecked dependencies". Five
other readers of `<root>/deps` in `ops` and `gatehouse` would miss it
the same way. The same run failed `gettext` with "could not remove
files ... `.seeding-76195-postgrex`: file already exists". The
`gettext` step runs beside `boundary.packages`, both seed one
package's build in one VM, and `Ops.Lanes` names its partial copy by
the OS pid alone, so the two seedings remove each other's copy. Four
tasks seeding one package at once failed this way in 3 of 4 runs.

## What Changes

- The hand-back and the worker re-point each link under the clone's
  `_build/*/lib/*/` that dangles there at the absolute path its twin in
  the checkout's `_build/` resolves to.
- A link that resolves inside the throwaway tree, such as a path
  dependency's `priv/` into the merged sources, is kept.
- The worker re-points on every commit it judges, so a shadow kept
  from before this change is repaired on its next run.
- The hand-back links the throwaway tree's `deps` to the lane's
  `deps/`, in place of setting `MIX_DEPS_PATH` for the checks.
- A seeding names its partial copy by the OS pid and a number unique
  in the VM, so two seedings at once never share it.

## Non-Goals

- `Record.extract/2` with `from:` in `lagrange_engine`. It would mend
  one module and leave every other dangling `priv/` and `include/`.
- Copying `_build/` with links dereferenced. A path dependency's
  `priv/` would then be the lane's copy, not the merged tree's.
- Changing how `mix gatehouse.lane.new` seeds a lane. Its clone keeps
  the depth of the main checkout's siblings, and its links resolve.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1173`; `testing/FR-934` adds a
  scenario for two seedings at once.

## Impact

- `gatehouse`: `Gatehouse.Handback`'s link repair.
- `gatehouse_openspec`: the plugin's `gate-worker.sh`.
- `ops`: `Ops.Lanes`' partial copy name.

## Consumers

- Axonn: its `.gatehouse.exs` turns on the hand-back and the
  background gate, which judge a cloned `_build/`, so their verdicts
  stop failing on a dependency link the lane itself resolves.
  Cost: none in code; one `lstat` per entry of `_build/*/lib/*/` per
  run.
  Escape hatch: none needed; only links that dangle change.
- Reelsberry, RESHER: the same through their pin.
  Cost: as for Axonn.
  Escape hatch: as for Axonn.
