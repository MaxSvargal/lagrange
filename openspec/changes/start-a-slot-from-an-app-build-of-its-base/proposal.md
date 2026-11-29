## Why

The owner's idea of 2026-11-28 09:30Z (translated): the slot starts from a precompiled `_build` of its own apps at its
base sha, a private copy and not a link, so the coder compiles only what it changed.

Today a seeded slot still compiles every umbrella package cold. The warm seed holds `deps/` and the dependency apps
only (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:211`, `keep_libs/3` copies the names found in `deps/` and
nothing else), `seed_slot/4` copies those (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:298`), and the scratch checkout the seed comes from compiles each
package's dependencies, never its own apps (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:477`, `mix deps.compile`). So the median Lagrange preparation is
834 s although the dependencies are seeded.

The two sibling changes leave this gap on purpose. `seed-each-packages-dependency-build-into-a-slot`
(`coding-loop/FR-1600`, landed) seeds a package's dependencies and names path dependencies a non-goal
(`openspec/changes/seed-each-packages-dependency-build-into-a-slot/proposal.md`, Non-Goals). The draft
`share-one-read-only-dependency-build-across-slots` (lane `lgsharedbuild-1128`, `0af406e6c`) lists "sharing the slots'
own apps" as a non-goal and keeps them compiling into the slot (its proposal, Non-Goals). No open change builds the
own apps ahead of time (grep of `openspec/changes` for warm, seed and build found none).

## Evidence

- Read in code: `Warm.fill/4` copies `_build/<env>/lib/<dep>` only for names in `deps/`
  (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:227`, `:250`); the own apps of the root and of each package never
  enter the seed.
- Read in Mix 1.20.4 (the version of `mise.toml`): a copied build of the own apps is reused only if the manifest's
  recorded working directory equals the current one (Mix lib/mix/lib/mix/compilers/elixir.ex line 104; the flag
  `--no-check-cwd` exists since v1.19.2, Mix lib/mix/lib/mix/tasks/compile.elixir.ex line 77). A slot is at another path than
  the scratch checkout, so without the flag every package recompiles in full. This is the fact the whole change turns
  on; see design D2.
- Read in Mix 1.20.4: a changed mtime alone does not recompile a source. A source is stale when its size changed, or
  its mtime differs from the manifest's and its digest differs or its beam is missing
  (Mix elixir.ex line 442 to `:452`, `digest_changed?/2` at `:520`, blake2b of the content at `:527`). A fresh
  `git worktree add` gives every file a new mtime and the same content, so it costs one read and one hash per source,
  no compile.
- MEASURED 2026-11-28 by the draft `0af406e6c` (its design Evidence, read only on 130): slot 3 holds 24 own apps in 83
  MB under six package builds and slot 8 holds 48 own apps in 124 MB; the median preparation is 834 s. How much of 834
  s is own-app compiling is not split by that figure; task 3.1 splits it.
- MEASURED 2026-11-28 by the orchestrator (translated from the brief): the target is a median Lagrange preparation
  under 300 s (plan-loops-1128).

## What Changes

- **`coding-loop/FR-1638`: the watch builds the own apps of a base sha and a slot starts from a private copy.** After
  a base move the watch compiles the root and each package of the scratch checkout at that sha (`mix compile`, test
  env), keeps the own-app builds (every `_build/<env>/lib/<app>` whose name is not in `deps/`) in
  `<warm>/<key>/apps/<sha>/`, and seals them with `COMPLETE` as a seed is. Seeding a slot copies the entry of the
  newest sha that is an ancestor of the slot's base (the base itself when whole), a copy that keeps file times, never
  a link, with links repaired as for dependencies (`testing/FR-1175`).
- **`coding-loop/FR-1639`: a copied build is valid at the slot's path.** The copy and the first compile in the slot
  keep Mix from recompiling a package whose sources did not change: the slot's compile passes `--no-check-cwd`, or
  the manifest's working directory is rewritten (design D2, decided by task 1.1's test). A store the compile would
  treat as stale (other Elixir or OTP, other cache key) is dropped, and the slot prepares cold as today.
- **`coding-loop/FR-1640`: the figure and the collection.** The prepare event records `apps: hit | miss | stale`; the
  store keeps the 2 newest shas of the base and drops older ones; the median Lagrange preparation over a day of
  slots seeded with an app build is under 300 s.

## Non-Goals

- Dependency builds: `coding-loop/FR-1600` and the draft `share-one-read-only-dependency-build-across-slots` own them;
  the store here lies beside them and never links.
- Linking or sharing the own apps between slots: the coder changes them, so each slot gets a copy.
- Lane worktrees and the 178 seats (`Gatehouse.BuildCopy`), which have their own seeds.
- Changing what the coder's `mix test` compiles beyond the working-directory flag.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1638`, `coding-loop/FR-1639` and `coding-loop/FR-1640`.

## Metric

- Median Lagrange slot preparation: under 300 s (834 s on 2026-11-28).
- Sources a no-op `mix compile` of a seeded slot compiles: 0 (every package's own apps on 2026-11-28).

## Impact

- Package `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` (`from_commit/5`, `build_packages/2`,
  `fill/4`, `seed_slot/4`, `prune/3`), `packages/lagrange_loop/lib/lagrange/loop/worktree.ex` (`warm/3`, the prepare
  step list `@prepare` at `:14`) and tests in `packages/lagrange_loop/test/lagrange/loop/app_build_test.exs`. No app,
  resource or Ash module.
- Order with the sibling drafts: this change adds a store beside the seed and touches `fill/4` and `seed_slot/4`, as
  the draft `share-one-read-only-dependency-build-across-slots` does; the second to land merges by hand.

## Consumers

- The Lagrange coding loop on 130: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` seeds each slot; the median preparation is 834 s.
- The RESHER loop on 130 through the same warm directory and `packages/lagrange_loop/lib/lagrange/loop/worktree.ex`: the same copy applies once its pool carries a store (not built here).

Cost: about 4 tasks in `lagrange_loop`, about 150 to 250 MB of disk per kept base sha (own apps of one slot: 83 to 124
MB plus the root's), and one more build per base move on the loop host (nice 19), where moves come every few minutes.
Escape hatch: a pool without `warm:`, a slot with no whole app store, or a store Mix would find stale prepares as it
does today.
