## Context

Three risks of `seed-each-packages-dependency-build-into-a-slot`, taken from the Risks section of `~/lanes/lgslotbuild-1128.md` (draft texts there: seed build cost, seed size, failed package builds). They share one builder and one directory, so they share one requirement.

## Decisions

- D1: one `prepared` event per seed build, `source` `seed_build`, so the existing `wall_ms` and `cpu_ms` fields carry the cost and no new event kind is added. `Prepared.report/1` reads the kinds it knows; task 1.1 reads `report/1` first and keeps the new source out of the slot hit rate.
- D2: `nice -n 19` is applied to the mix children of `build_packages/2` only; the root seed's build keeps its own command line (`opts[:cmd]`).
- D3: the byte bound is a pool setting with a default of 4 times the newest seed's size, so a host with no setting still bounds itself. Task 1.2 reads the settings schema (`declare-gatehouse-settings-in-one-schema`) for the place before choosing the key.
- D4: the failed line in `COMPLETE` is written below the manifest, so an older parser that reads the manifest lines only still finds the seed whole.

## Evidence

- Code read on origin/main 0e44df1a5: `packages/lagrange_loop/lib/lagrange/loop/warm.ex:389-408` (`prune/3`, `@keep 3`, `@unused_days 7`), `:474-496` (`build_packages/2`), `:124-140` (`seed/2` reads the sizes `COMPLETE` names), `packages/lagrange_loop/lib/lagrange/loop/prepared.ex:54` (`run_mix/3`).
- MEASURED by lane lgslotbuild-1128 (report `~/lanes/lgslotbuild-1128.md`, Risks), not re-measured here: `lagrange_engine`'s `_build` is 143 MB per slot; 23 package builds.
- Not measured: the real seed's wall and CPU time. That is what `FR-1633` records; the first real seed after landing is the proof of `FR-1600` itself.

## Risks

- The `nice` child may run for a long time on a saturated host; the watch does not wait for it (`refresh/4` starts it as a task), so a slow seed delays only the first seeded slot of its key.
