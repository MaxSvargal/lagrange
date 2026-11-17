## Why

MEASURED 2026-11-17 on the Mac: to skip a cold compile the orchestrator
copied `_build` from a sibling worktree (`cp -Rc`) after a fresh
`mix deps.get`. `_build/*/lib/<dep>/priv` are relative symlinks into
`deps/<dep>/priv`, and the fresh `deps/` held no built NIFs
(`picosat_elixir`'s `picosat_nif.so`, `brotli`'s `brotli.so`). The starter
check of the step "packages compile alone" (`ops/lib/starter.ex:34`) then failed
with a NIF load error, and one prepush was lost.

A warm `_build` is made by hand today in three ways, and each has a hole:

- `mix gatehouse.lane.new` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex:182`) clones the invoking checkout's `deps/` and
  `_build/` (`testing/FR-1109`) but only for a worktree it creates, from
  the checkout it runs in, with no check that the two are consistent.
- `Ops.Lanes.prepare_deps/3` brings `deps/` to the lock (`testing/FR-1045`)
  and `Handback` repairs dangling links in a throwaway clone
  (`testing/FR-1175`), but neither builds a missing dependency artifact.
- A land worktree made by `git worktree add` gets none of it.

The first sign of a missing artifact is a NIF load error deep inside a
gate, minutes in.

## What Changes

- **One command warms a worktree (`testing/FR-1326`).**
  `mix gatehouse.worktree.warm [DIR] [--from SIBLING]` creates or refreshes
  the `deps/` and `_build/` of the land or lane worktree `DIR` from a
  sibling worktree (or the main checkout) whose `mix.lock` is equal,
  repairs the links as `testing/FR-1175` does, and runs
  `mix deps.compile DEP` only for each dependency whose built artifact is
  missing. With a different lock it falls back to `deps.get` and a normal
  compile.
- **A cheap check names the missing artifact (`testing/FR-1327`).**
  `mix gatehouse.worktree.check` reads `_build/*/lib/*/` links with `lstat`
  and the native dependencies' `priv/`, starts no `mix`, and refuses with
  the dependency and the fix when a link dangles or a native dependency
  holds no shared object. `Ops.Starter.check/2` and the warm command run it
  first.

## Non-Goals

- A shared cache directory across hosts. A sibling is enough for the Mac
  and the loop host; a cache is a later change if siblings run out.
- Copying a `_build` across Elixir or OTP versions, or `MIX_ENV`s: the
  warm command refuses a source whose `.mix` or compile manifests name
  another version.
- The loop's warm slots (`start-loop-worktrees-from-a-warm-build`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: ADDED `testing/FR-1326` and `testing/FR-1327`.

## Impact

- `gatehouse_openspec`: `Gatehouse.OpenSpec.LaneNew.clone_in/2` becomes the
  copy step of the new `Gatehouse.OpenSpec.Warm`; two Mix tasks.
- `gatehouse`: the link repair of `testing/FR-1175` is called, not copied.
- `ops`: `Ops.Starter.check/2` runs the check first.

## Overlap with existing changes

This extends, and does not duplicate, the existing warm-build work:
`prepare-a-worktree-once-per-lock` (archived) and `testing/FR-1109`
(`gatehouse.lane.new`) for the clone and the once-per-lock preparation;
`resolve-a-cloned-builds-links` for the link repair, which the new module
calls; `start-loop-worktrees-from-a-warm-build` for the loop host's warm
slots and seed, which this change leaves alone and which may later call
the same check. What none of them has: a refresh of an existing
worktree, a sibling that is not the invoking checkout, and a check for a
dependency artifact that was never built.

## Risks and decided questions

- Decided: the check treats a dependency as native when its sources hold
  `c_src` or a `Makefile`; a missing shared object there is a refusal.
- Open: whether `prepush` should run the check as its first step. The pick
  is yes, as a cheap-tier step, after the task proves its cost under a
  second.

## Metric

- Prepushes lost to a missing dependency artifact: 1 on 2026-11-17.
  Target: 0, the refusal arriving within seconds and naming the fix.
