## Why

The owner's idea of 2026-11-28 (translated): reuse the same dependency builds across agents so the filesystem is not
loaded; agents may not change anything in `deps/` or `node_modules`; an agent that really must change a dependency
asks for it, and the platform gives it a private copy of a pre-warmed build; after a merge the builds are raised for
everyone; agents on other pins get builds fetched ahead of time.

Today every loop slot holds its own copy of the dependency builds. `Lagrange.Loop.Warm.seed_slot/4` hard-links the
seed's `deps/` file by file (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:306`) but copies every
`_build/test/lib/<dep>` into the slot (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:275`), and each package's
dependencies are compiled again inside the slot. Change `seed-each-packages-dependency-build-into-a-slot` (lane
lgslotbuild-1128, not on main yet) puts the package builds into the seed, but copies them into each slot as well, so
it moves the compile CPU into one place and keeps the disk cost per slot. The loop host's disk is 94% used.

Nothing stops an agent from writing a dependency either. Lagrange's `.gatehouse.exs` holds no `readonly:` key, so the
protected-path guard (`packages/gatehouse_openspec/lib/gatehouse/open_spec/protected_paths.ex:66`, Bash only:
`packages/gatehouse_openspec/priv/claude_plugin/hooks/hooks.json:16`) and the `readonly` step
(`packages/gatehouse/lib/gatehouse/readonly.ex:34`) protect no path at all here, and `deps/` is ignored by git
(`.gitignore:3`), so the commit-time step could not see a write there even with a glob. Because `deps/` files are
hard links shared by the seed and every slot at its key, one agent's in-place write to `deps/<dep>/lib/x.ex` changes
that file for the seed and for every other slot at once.

## Evidence

All MEASURED 2026-11-28 on dev1 (130), read only, under `~/loops/_loop/` alone.

- `df -T ~/loops/_loop/slots`: `/dev/vda1 ext4`, 309,554,112 KB, 274,957,092 used, 18,852,076 free (94%).
- Slots: 14 Lagrange slots (pool `lagrange-8671cc63`) and 12 RESHER slots (`resher-95382337`). The 13 Lagrange slots
  that hold a `.key` are on 5 lock keys (7 on `5be9b136`, 3 on `d3aed885`, one each on `4480d8dd`, `50b84ad6`,
  `191ea741`); the RESHER slots with a key are on 2.
- Lagrange slot 3 (`du -sh`): `deps/` 117 MB, `_build/test/lib` 208 MB of which the 126 dependency apps are 114 MB,
  6 `packages/*/_build` trees 456 MB of which 267 dependency apps are 302 MB and 24 own apps 83 MB.
- Lagrange slot 8: 23 package builds, 1,254 dependency apps 1.2 GB, 48 own apps 124 MB.
- All 14 Lagrange slots together: 5,010 dependency app trees under `_build/test/lib` and `packages/*/_build/test/lib`
  hold 4.9 GB, each a private copy; the 14 `deps/` trees together hold 848 MB on disk (one `du` counts a hard link
  once; `deps/ash/lib/ash.ex` in slot 3 has 7 links, so `deps/` is already shared by the slots of one key).
- Seeds: `~/loops/_loop/warm/` holds 7 keys, 2.1 GB; the seed `5be9b136` is 231 MB (`deps/` and the root's dependency
  apps only). Its files are `rw-rw-r--`, owner dev1, group resher, and `seed_slot/4` writes `USED` into the key's
  directory on every seeding (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:446`).
- RESHER slot 1: `deps/` 260 MB with link count 1 (not shared), 131 of 140 `_build/test/lib` apps are dependencies,
  120 MB, `assets/node_modules` 20 MB with link count 1.
- Preparation time: the median Lagrange slot preparation is 834 s over one day (`mix lagrange.loop prepared --days 1`,
  taken by the orchestrator and given in the brief; not run here: the lane may not call `mix lagrange.loop`). How
  much of it is dependency compiling is not split by that figure; task 4.1 splits it by `source`.
- Own-app builds of slots (`_build/<env>/lib/<entry>` with no `deps/<entry>`): slot 3 holds 97 MB (root, test), 97 MB
  (root, dev) and 94 MB (6 packages, test); slot 8 holds 95 MB and 181 MB (23 packages, test). Copying slot 8's 110
  own-app trees (272 MB) took 15.5 s at `nice -n 19` and load 73. The disk is now 96% used, 14.4 GB free.
- Mix 1.20.4 decides a source is stale by size, then mtime and digest, so a checkout's new mtimes recompile nothing; its
  manifest holds the working directory and a different one forces a full compile (design D7, elixir.ex line 449 and
  elixir.ex line 103).

## What Changes

- **`coding-loop/FR-1602`: one read-only dependency build per key, linked into every slot.** The existing warm seeds
  (`coding-loop/FR-446`) become the store: once a seed is sealed, its links are pointed into the seed itself and every
  file and directory loses its write bits. Seeding a slot makes `deps/<dep>`, `_build/test/lib/<dep>` and (with
  `seed-each-packages-dependency-build-into-a-slot`) each `packages/<p>/_build/test/lib/<dep>` a symbolic link to the
  seed's entry instead of a copy or hard links; the slot's own apps still compile into the slot's `_build`. A write
  into a linked entry fails with `EACCES`. `USED` moves out of the key directory.
- **`coding-loop/FR-1603`: a dependency is changed only in a private copy asked for by a command.** `deps/**`,
  `**/mix.lock`, `**/assets/node_modules/**` and `**/package-lock.json` become protected for an agent, and the refusal
  names the command `mix lagrange.slot.own_deps`, which copies the slot's linked entries into the slot, marks the slot
  `own <key>` and never links it again while that loop holds it; at the slot's return the private copy is removed.
- **`coding-loop/FR-1604`: builds are made before they are needed and collected after.** The watch builds the
  missing key after every base move (as now), after every pin raise, and for every live `loop/*` or `lane/*` branch
  whose lock key differs from the base's, at the lowest CPU and IO priority on the loop host (or the check host, once
  it has an idle filler). Collection stays `coding-loop/FR-446`'s (keep 3, 7 days); a key a live slot links and the
  base's key are never collected.
- **`coding-loop/FR-1605`: `node_modules` the same way.** A product's `assets/node_modules` is stored once per key of
  `package-lock.json` and the Node version, read-only, and linked into the slot in place of today's clone or `npm ci`
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex:300`).
- **`coding-loop/FR-1611`: a slot starts from a prebuilt copy of the product's own app builds.** The owner's second
  idea of 2026-11-28 (translated): "why not precompile at the start, so that during the work the slot compiles only the
  part it changed?" The store also holds, per commit of main that the watch prebuilt, the compiled `_build` of the
  product's own apps and of each umbrella package for test and dev. A slot starts from a private copy of the build of
  its base commit (copied, not linked: the coder writes into it), relocated to the slot's path, so its first compile
  rebuilds the changed files, their dependents and the modules that hold their own path. Prebuild runs after every main
  landing, incrementally, at the lowest priority.

## Non-Goals

- Linking the slots' own apps (`lagrange_*`, the product): they are what an agent changes, so `coding-loop/FR-1611` copies them.
- Reflinks or hard links for `_build`: ext4 on 130 has no reflinks (`cp --reflink=auto` falls back to a full copy,
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex:341`), and a hard link is changed by any writer that
  truncates in place.
- Building the package seeds themselves: that is `seed-each-packages-dependency-build-into-a-slot`, which this change
  builds on.
- Lane worktrees and the 178 seats (`Ops.Lanes.seed_builds/2`, `Gatehouse.BuildCopy`): the loop's slots only.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1602`, `coding-loop/FR-1603`, `coding-loop/FR-1604`, `coding-loop/FR-1605` and
  `coding-loop/FR-1611`.

## Metric

- Private dependency-build bytes in the 14 Lagrange slots: 0 (4.9 GB on 2026-11-28).
- Store size: one tree per live key, about 231 MB per key today and about 1.4 GB per key with every package's
  dependencies seeded (slot 8's 1.2 GB plus the root's 231 MB).

- Own-app build a slot copies at its start: about 0.19 GB (slot 3) to 0.28 GB (slot 8) for test and about 0.1 GB for
  dev, from `<warm>/builds/<commit>` (about 0.4 GB per kept commit, three kept, about 1.2 GB).
- Preparation of a seeded slot: the 834 s median (a brief figure, not run here) falls to the copy (15.5 s for 272 MB at
  load 73, measured), the relocation and the compile of the changed files and the path-bound modules; task 4.1 measures
  the rest.

## Impact

- Package `lagrange_loop` (also for `coding-loop/FR-1611`: a `builds/<commit>` store, the copy and relocation in
  `seed_slot/4`, the incremental prebuild in `refresh/4`): `packages/lagrange_loop/lib/lagrange/loop/warm.ex` (`fill/4`, `seed_slot/4`, `prune/3`,
  `refresh/4`, `touch/1`), `packages/lagrange_loop/lib/lagrange/loop/worktree.ex` (`warm/3`),
  `packages/lagrange_loop/lib/lagrange/loop/slot.ex` (return), `packages/lagrange_loop/lib/lagrange/loop/watch.ex`
  (the prebuild list), a new task `mix lagrange.slot.own_deps`, and tests in
  `packages/lagrange_loop/test/lagrange/loop/shared_build_test.exs`. No app, resource or Ash module.
- Package `gatehouse_openspec`: the guard's message for a dependency path, and the `node_modules` route of
  `Gatehouse.OpenSpec.LaneNew.node_modules/3`.
- The root `.gatehouse.exs` gains `readonly:` globs: a person's edit, as task 2.1 says.

## Consumers

- The Lagrange coding loop on 130: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` seeds 14 slots on 5 keys, 4.9 GB of private dependency builds.
- The RESHER loop on 130 through the same warm directory and `packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex`: 12 slots, `deps/` not shared, `node_modules` cloned or installed per slot.
- Change `seed-each-packages-dependency-build-into-a-slot`: its package builds are stored once instead of once per slot.

Cost: about 9 tasks in `lagrange_loop` and `gatehouse_openspec`, one person edit of `.gatehouse.exs`, and a store
that must stay readable by every account a coder runs as.
Escape hatch: `mix lagrange.slot.own_deps` gives one slot a private, writable copy; a pool without `warm:` seeds
nothing and works as before.
