# Tasks

Owner decision of 2026-12-19 (lane lgashgen-1219); see proposal.md.

## 1. Generated Ash sections stop blocking

- [x] 1.1 The readonly step passes a `contract.md` whose only change is a region equal to the sync's output, recomputed (`Gatehouse.OpenSpec.AshSync.written/3`). Verify `verification/FR-9201/S1` to `S3`: `mix test test/gatehouse/open_spec/ash_sync_test.exs` in packages/gatehouse_openspec green. {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec.ex:97 -- dropped `AshSync.written/3` from `readonly_written/3`; S1 failed
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_sync_test.exs:213 -- a regenerated Ash section passes
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_sync.ex:188 -- passed every candidate without recomputing the region; S3 failed
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_sync_test.exs:240 -- a hand-edited Ash section that differs from the sync output is refused
- [x] 1.2 The loop lander, `mix gatehouse.hotfix.land` and `mix lagrange.ship` commit the regenerated sections as `specs: regenerate Ash sections`, and `ash_sync --check` regenerates first off the base. Verify `gates/FR-2000/S1`: `mix test test/gatehouse/merge_drivers/ash_sections_test.exs` and `test/gatehouse/hotfix_land_test.exs` in packages/gatehouse green. {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/merge_drivers.ex:146 -- matched a clean index instead of a changed one, so nothing was committed; S1 failed
  Caught-by: packages/gatehouse/test/gatehouse/merge_drivers/ash_sections_test.exs:36 -- stale generated sections land as one derived commit
