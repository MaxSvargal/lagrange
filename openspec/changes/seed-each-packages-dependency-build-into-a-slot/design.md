## Context

A seed (`coding-loop/FR-446`) is `<warm>/<key>/` with `deps/`, `_build/<env>/lib/<dep>` and `COMPLETE`, filled by
`Lagrange.Loop.Warm.fill/4` from a scratch checkout the watch prepares (`from_commit/5`), and copied into a slot by
`seed_slot/4` when the slot's lock key moved (`Lagrange.Loop.Worktree.warm/3`). A slot keeps every `_build/` between
loops (`Slot.switch/4` cleans with `-e _build/`), so a package build made in a slot stays for that slot's next loop at
the same key, but every new slot and every package of a reseeded slot starts with no dependency built.

## Evidence

- MEASURED 2026-11-28 on dev1, read only: 14 Lagrange slots with 0 to 23 package builds; slot 8's hold 1,247
  dependency apps named in `deps/`; no seed under `~/loops/_loop/warm/` and not the scratch checkout holds a package
  build (proposal, `## Evidence`).
- The scratch is cleaned with `-e /deps -e /_build` (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:425`), so a
  package build there is removed at the next key.
- `Worktree.prepare/2` runs only the root's `deps.get`, `compile` and the product's `prepare:` steps, all at the root
  (`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:209`).

### Measured effect (task 2.1)

- MEASURED 2026-11-28 on the 178 lane gate, `precommit-step:affected` of the tests alone at 07837cf5d (tree
  063eaff4c, seat 1, exit 1): on the base, `coding-loop/FR-1600/S1` fails because the seeded slot's
  `packages/pkg/_build/test/lib/dep_a` does not exist, so the package's first compile builds its one fixture dependency;
  `S2` passes on the base (a package with no seeded build compiles `dep_a`). With the change, S1 asserts that the
  compile builds 0 dependencies. The fixture's mix is a stand-in that builds a dependency it finds unbuilt, as the
  tests of `coding-loop/FR-446` and `FR-447` use; no real Mix compile timing was taken.
- Not measured: a real slot figure. Taking one needs a Mix compile in a slot, which this lane may not run on 130 and
  cannot run on 178 outside the lane gate. Derived bound from the slot figures above: a package's first compile in a
  new slot builds up to 115 dependency apps (lagrange_admin_kit) before; 0 after, once the seed of its key holds it.

## Decisions

### D1. The seed builder compiles each package's dependencies

Copying what the source holds seeds nothing today, because the scratch never builds a package. After the scratch's
preparation, `from_commit/5` runs `mix deps.compile` with `MIX_ENV=test` in each `{apps,packages}/*` directory holding
a `mix.exs`, one after the other, through the same `:cmd` seam as the preparation, with `MIX_DEPS_PATH` the scratch's
`deps/` unless the package has its own (the rule the gate uses, `Gatehouse.Tests.ReachReplay`). A package whose
command fails is left out; the seed is still sealed. This runs once per lock key in the watch's background task, in
place of once per slot and package.

### D2. One key per package, stored beside its builds

The seed holds `<package>/_build/<env>/lib/<dep>` for the apps named in the source's `deps/` (path dependencies,
other packages, compile again since their builds hold source paths) and `<package>/KEY`. The key is `Warm.key/3` of
the package's lock and the package's own `config/*.exs`: a package whose config does not configure a locked dependency
gets the key of the lock alone; one that does (lagrange_loop configures `:ash`) gets its own. The root's key already
covers the lock and the toolchain, so a package key differs only on its config. `seal/3` lists the new files in the
manifest, so a damaged package build makes the seed damaged and rebuilt, as for the root.

### D3. Seeding copies only a package at the same key

`seed_slot/4`, after the root's apps, copies a package's apps into the slot when the slot holds that package and the
key of the slot's package equals `KEY`; then it repairs the links of that `lib` as for the root. Other packages and
the slot's other apps stay as they are.

### D4. The scratch keeps nested builds

The scratch's clean becomes `-e deps/ -e _build/` (any depth), as a slot's is, so the next key's `deps.compile`
builds only the dependencies the lock moved.

### Skipped

- Seeding a package from the root's build or another package's (`Ops.Lanes.seed_builds/2`): optional dependencies a
  package does not hold change a dependency's compiled code; per-package builds avoid that rule.
- A separate pool of package seeds: the package builds live and die with the root seed of their lock.

## Risks

- The seed build costs one `deps.compile` per package per lock key on the loop host, about the CPU one fully used slot
  spends today; it runs in the watch's background task, as the root seed's preparation does.
- A seed with package builds is larger (lagrange_engine alone 143 MB per slot); the 3-key pruning bounds it.
- A package that reads a dependency's config from the root config at compile time (`import_config` of a root file) is
  keyed on the root key only; such a config change also moves the root key, so the seed is rebuilt.
