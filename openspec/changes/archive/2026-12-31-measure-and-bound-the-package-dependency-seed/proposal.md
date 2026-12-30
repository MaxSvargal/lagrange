## Why

`seed-each-packages-dependency-build-into-a-slot` (`coding-loop/FR-1600`, landed on main) makes the watch run `mix deps.compile` in every package of the scratch checkout once per lock key (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:474-496`, `build_packages/2`). The lane that built it (`lgslotbuild-1128`) left three risks of that builder as texts without a draft. This change turns them into one requirement, since all three concern the same builder and the same seed directory.

- **The cost is unmeasured and un-niced.** `build_packages/2` runs each package through `Lagrange.Loop.Prepared.run_mix/3` (`packages/lagrange_loop/lib/lagrange/loop/prepared.ex:54`), with no `nice`, in the watch's background task (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:402-420`, `refresh/4`). It spends about one fully used slot's dependency compiles once per lock key on the loop host, which runs at 90 to 100 % load by design. No `prepared` event (`coding-loop/FR-451`, `packages/lagrange_loop/lib/lagrange/loop/prepared.ex:1-10`) records the build, so the saving of `FR-1600` per slot cannot be set against its cost.
- **The seed has a count bound and no byte bound.** `prune/3` keeps the 3 newest keys and drops keys unused for 7 days (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:25-26`, `packages/lagrange_loop/lib/lagrange/loop/warm.ex:389-408`). A seed with 23 package builds grows by up to about 23 x 100 MB (`lagrange_engine`'s `_build` is 143 MB per slot, MEASURED by `lgslotbuild-1128`, not re-measured here), and 3 such keys sit beside the root seed.
- **A failed package build is silent.** A package whose `deps.compile` exits non-zero loses its `_build/<env>/lib` and is left out of the seed (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:489-493`); nothing names it in `COMPLETE` or the watch log, so it builds in each slot as before and nobody sees which package that is.

## What Changes

- **`coding-loop/FR-1633`: the package seed is measured, bounded in bytes and names what it left out.**
  - The builder runs each package's `mix deps.compile` under `nice -n 19` and records one `prepared` event for the whole seed build with `source` `seed_build`, its `wall_ms` and `cpu_ms`, and the number of packages built. `Prepared.report/1` keeps reading `slot`, `seed` and `cold` only.
  - The seed's byte total is written to `COMPLETE` (it names each file's size already, `packages/lagrange_loop/lib/lagrange/loop/warm.ex:124-140`), and `prune/3` also drops the oldest unlive keys while the sum of all keys exceeds a byte bound read from the pool settings, never a live key and never the newest key.
  - A package whose `deps.compile` fails is named in `COMPLETE` (a `FAILED <package>` line the parser ignores for the manifest) and in one watch log line.

## Non-Goals

- The key rule of `FR-1600`, the copy into a slot, or the root seed's build.
- Changing the count bound (3) or the 7 day rule.
- A retry of a failed package build.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1633`, beside `coding-loop/FR-1600`.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Seed builds with a recorded wall and CPU time (2026-11-28) | 0 | every build |
| Bytes of the warm pool bounded | no bound (3 keys) | under the pool setting |
| Failed package builds named in `COMPLETE` and the log | 0 of any | every one |

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/warm.ex` (`build_packages/2`, `prune/3`, `COMPLETE` writer and parser), `packages/lagrange_loop/lib/lagrange/loop/prepared.ex` (the event), `packages/lagrange_loop/lib/lagrange/loop/watch.ex` (the log line).
