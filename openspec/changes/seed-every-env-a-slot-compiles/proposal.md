## Why

A loop slot on a lock key whose warm seed is whole still compiles dependency apps. On 130.17.17.61 on 2026-11-29 the load sat at 104 on 16 cores and the loop's start gate held every new turn ("load:/home/dev1/loops/_loop/turns: waiting: load 104 over 40"); busy BEAMs ran in RESHER slots compiling `deps/lagrange/packages/gatehouse`, `gatehouse_openspec`, `phoenix_live_view` and `ash_postgres`, and in Lagrange slots compiling `deps/ash` in `dev`. `Lagrange.Loop.Warm` seeds only the `test` env (`lagrange@301f8d47a:packages/lagrange_loop/lib/lagrange/loop/warm.ex:24`), copies only the apps named by the top-level directories of `deps/` (`lagrange@301f8d47a:packages/lagrange_loop/lib/lagrange/loop/warm.ex:225`), so a git dependency's in-tree packages are never seeded, and copies Mix's manifests unchanged (`lagrange@301f8d47a:packages/lagrange_loop/lib/lagrange/loop/warm.ex:334`), so they keep naming the scratch checkout. The seed's mix commands run at normal priority beside the turns.

## What Changes

- The seed holds the dependency apps of every env a turn compiles, `test` and `dev`, for the root and each package, and the apps of a dependency's in-tree packages (`deps/<dep>/{apps,packages}/<app>`) beside the top-level ones (`coding-loop/FR-1902`).
- A slot seeded from the seed gets each env's apps, and every absolute path in the copied apps' Mix manifests (`_build/<env>/lib/<app>/.mix/compile.*`) that names the seed or its checkout names its twin in the slot; every mix command of a seed build runs under `nice -n 19` (`coding-loop/FR-1903`).

## Non-Goals

- Changing the lock key: the key still hashes the `test` env, so seeds already whole stay whole.
- Keeping a seed build alive across a restart of the watch that started it; the writer stays one per key.
- Seeding the product's own apps; they compile in each slot as now.

## Impact

`packages/lagrange_loop` (`Lagrange.Loop.Warm`, `warm.ex` only).

## Consumers

- RESHER's loop on 130.17.17.61: a slot at a whole key no longer compiles `gatehouse`, `gatehouse_openspec`, `lagrange_kernel`, `lagrange_resource`, `lagrange_loop`, `lagrange_test_kit` and `lagrange_host` from `deps/lagrange/packages`, nor any dependency in `dev` (`packages/lagrange_loop/lib/lagrange/loop/worktree.ex`).
  Cost: a seed holds two envs, about twice the `_build` bytes of a seed now, and the seed build runs one more `mix deps.compile` per package.
  Escape hatch: `envs: ["test"]` to `Lagrange.Loop.Warm.fill/4` and `Lagrange.Loop.Warm.seed_slot/4` seeds one env as before.
- Lagrange's own loop: its slots compile only its packages' own apps in `dev` and `test` (`packages/lagrange_loop/lib/lagrange/loop/watch.ex`).
  Cost: the same.
  Escape hatch: the same.
