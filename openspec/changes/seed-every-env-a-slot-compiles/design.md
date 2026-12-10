## Context

`Lagrange.Loop.Worktree.warm/3` seeds a slot from the warm seed of its lock
key when that seed is whole, then prepares it with `deps.get`, `compile` and
`gatehouse.githooks` under `MIX_ENV=test`
(`lagrange@301f8d47a:packages/lagrange_loop/lib/lagrange/loop/worktree.ex:227`).
`Lagrange.Loop.Warm.fill/4` copies `_build/test/lib/<dep>` for each name in
`deps/` (`lagrange@301f8d47a:packages/lagrange_loop/lib/lagrange/loop/warm.ex:225`)
and `seed_slot/4` copies them back with `File.cp_r!/2`
(`lagrange@301f8d47a:packages/lagrange_loop/lib/lagrange/loop/warm.ex:334`).
The watch starts the seed build with `Task.start/1`
(`lagrange@301f8d47a:packages/lagrange_loop/lib/lagrange/loop/warm.ex:436`),
and `build_packages/2` runs `mix deps.compile` in each package in `test`
only (`lagrange@301f8d47a:packages/lagrange_loop/lib/lagrange/loop/warm.ex:489`).

## Evidence

All read on 130.17.17.61 on 2026-11-29 between 06:00Z and 06:20Z, as dev2,
read only (the loop database in a `BEGIN READ ONLY` transaction).

- Which env. BEAMs by working directory and `MIX_ENV`: RESHER slots 2, 5
  (root) and 4 (`deps/phoenix_live_view`), 6 (`deps/ash_postgres`) in
  `test`; Lagrange slots 4 (`deps/ash`), 8 and 9 with no `MIX_ENV`, so
  Mix's `dev`. Every RESHER slot holds `_build/dev` with 132 or 133 apps
  built in the slot (slot 5: `_build/dev/lib/gatehouse` at 2026-11-28
  22:15 MSK); no seed holds a `_build/dev`.
- In-tree packages. The RESHER scratch
  `/home/dev1/loops/_loop/warm/.scratch/resher/_build/test/lib` holds 149
  apps; the newest seed `f09ffad5...` holds 140. The nine missing ones are
  `dated_records` and `resher` (the product's own) and `gatehouse`,
  `gatehouse_openspec`, `lagrange_host`, `lagrange_kernel`,
  `lagrange_loop`, `lagrange_resource` and `lagrange_test_kit`, the path
  apps RESHER takes from the git dependency `deps/lagrange/packages/*`.
- Manifests. 10 of the seed's `_build/test/lib/*/.mix/compile.erlang`
  files (`expo`, `jose`, `mint`, `plug`, ...) and every `compile.elixir`
  (10 absolute paths each, `gatehouse`'s naming
  `.scratch/resher/deps`, `.scratch/resher/_build/test` and
  `.scratch/resher/deps/lagrange/packages/gatehouse`) name the scratch
  checkout. Seeded slot 3 holds 11 manifests naming `.scratch`. Mix
  compiles a path dependency on every run and judges it by that manifest,
  and recompiling an Erlang app whose manifest names another checkout
  deletes that checkout's beams.
- Cost. `prepared` events of the 48 hours before: RESHER `seed` preparations
  averaged 619 s CPU (5 runs), Lagrange `seed` ones 384 s (16 runs); RESHER
  `cold` 1161 s (12 ok) and 99 failed cold ones, 4.6 CPU hours. In all 20.8
  CPU hours went to slot preparation.
- Key. The keys of the RESHER slots (`5a9cc227...`, `68c7d228...`,
  `f09ffad5...`) and of the scratch match whole seeds: the key does not
  miss. The Lagrange key `5be9b136...` has no `COMPLETE`: its lock holds the
  pid of the running watch (taken 08:34 MSK) and four `.lock.stale-*` files
  from 03:13 to 05:39 MSK hold writers since gone: a restart of the watch
  ends the build its `Task.start/1` ran (67 `watch_started` events in 30 hours).

## Decisions

- Seed `test` and `dev`, the two envs the evidence shows turns compile;
  the key keeps hashing `test`, so whole seeds stay whole and are filled
  with `dev` at the next lock move.
- Name the dependency apps by the directories of `deps/` and of
  `deps/*/{apps,packages}/*` holding a `mix.exs`, rather than by
  excluding the product's apps: the product's own root app has no
  directory to name it.
- Relocate in `seed_slot/4`, not in `fill/4`: the slot's path is known
  only there, and the seed keeps the bytes its `COMPLETE` sizes.
- `nice -n 19` wraps the mix runner of the seed build, so the stand-in of
  a test sees the same argv.
- Left out: running the seed build outside the watch's VM so a restart
  does not end it; that is a change to how the watch starts work.

## Decision: one more linking test in the loop package

`packages/lagrange_loop/test.ceiling` raises `hygiene_link` from 3 to 4 for
`packages/lagrange_loop/test/lagrange/loop/warm_seed_test.exs`
(`coding-loop/FR-1903/S1`): pruning a slot's orphans is only observable through
a real symlink from the slot's `src` to a sibling directory in the test's own
tmp dir. The person agreed to the raise on 2026-12-09.
