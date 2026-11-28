## Why

RESHER asked for this as request P3 of its change 227 (RESHER `openspec/changes/227-bound-merged-test-items-on-a-seat-without-durations/design.md`, D3, at resher@0b49d85e). On 2026-11-27 a RESHER precommit on a 178 seat with no recorded test durations (gate log 524cfbe1-precommit-5e94f84) planned 29 test items of 14 to 16 files each at a predicted 6 s, merged nine of them into one BEAM (`test-10of29+8`, 139 files) and ran past the seat's wall time of 3600 s. By the recorded file times of the dev1 clone the 139 files add up to 2138 s, not the predicted 54 s (RESHER 227 design.md, `## Evidence`). Two rules of Lagrange made the plan:

- A test file with no recorded time counts its tests times the median per-test time, and with no recorded test at all times a constant 100 ms (`packages/gatehouse/lib/gatehouse/tests/prediction.ex:17`, `packages/gatehouse/lib/gatehouse/tests/prediction.ex:61`, `packages/gatehouse/lib/gatehouse/tests/prediction.ex:75`). RESHER measured 6219 s over 4213 tests, about 1500 ms (RESHER 220 design.md, cited by RESHER 227 design.md D3).
- Items below the merge floor merge into one BEAM whatever their basis (`packages/gatehouse/lib/gatehouse/tests/item_merge.ex:35`). The item check already carries the files without a record (`packages/gatehouse/lib/gatehouse/tests/item_merge.ex:70`, field `missing`), but the pack never reads it. A guess at 100 ms per test is the one prediction that cannot be trusted, and it is the one that is packed.

Searched first (`fallback_test_ms`, `fallback`, `unrecorded`, `no recorded`, `missing` over `openspec/changes` and `openspec/specs`): no change makes the fallback a setting or keeps unrecorded files apart. Related and approved, and not repeated here: `run-small-test-items-of-a-directory-in-one-beam` (`testing/FR-1331`, the merge itself and its floor) and `count-each-test-items-start-overhead-in-its-plan` (the start overhead in the plan's wall time). `select-diff-tests-that-have-no-recorded-pass` (`testing/FR-1504`) and `share-the-test-pass-store-across-a-hosts-seats` (`testing/FR-1505`) answer RESHER P1 and P2; this change is P3 only.

## What Changes

- **`testing/FR-1605`: an item whose files all have no recorded time is not merged.** In `Gatehouse.Tests.ItemMerge.merge/2` such an item stays as the cut made it, as an item of the floor or more does today. An item with at least one recorded file merges as before (`testing/FR-1331`). The step report names the number of unrecorded items it left alone.
- **`testing/FR-1606`: the per-test fallback time is the `tests: [fallback_test_ms:]` setting.** `Gatehouse.Tests.Prediction.per_test/2` ends in the setting, not in the constant. The default stays 100, so no project changes unless it sets the key; a value that is not a positive integer is a settings error.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1605` and `testing/FR-1606`. `testing/FR-1331` keeps its rule for recorded items.

## Non-Goals

- The merge floor and its measure (`testing/FR-1332`), the start overhead in the plan, the selection of files, the shared pass store (`testing/FR-1505`).
- A different estimate for an unrecorded file than tests times a per-test time; only the number is a setting.
- Setting RESHER's value: RESHER sets `fallback_test_ms: 1500` in its own `.gatehouse.exs` after its pin carries this change (RESHER 227 task 3.1).

## Metric

- Files of one item with no record in the RESHER precommit of 2026-11-27: 139 of 139 in the largest merged item, target 0 merged unrecorded items. Falsified by a plan line of a seat with no durations that shows `+N` on an item whose files are all unrecorded.

## Impact

- `packages/gatehouse/lib/gatehouse/tests/item_merge.ex` (the pack's split), `packages/gatehouse/lib/gatehouse/tests/prediction.ex` (the fallback), `packages/gatehouse/lib/gatehouse/tests/settings.ex` (the key, its check and its default, at `packages/gatehouse/lib/gatehouse/tests/settings.ex:80`, `packages/gatehouse/lib/gatehouse/tests/settings.ex:111`, `packages/gatehouse/lib/gatehouse/tests/settings.ex:165`), and the call in `packages/gatehouse/lib/gatehouse/tests/lanes.ex:2109`.
- Package `gatehouse`; no app, resource or other package changes.

## Consumers

- `packages/gatehouse/lib/gatehouse/tests/prediction.ex`: RESHER change 227 (D3 and task 3.1) drops its hand-set `merge_floor: 20` and sets `fallback_test_ms: 1500` once its pin carries this change.
  Cost: a seat with no durations runs more BEAM starts (one per unrecorded item), about 116 to 147 s each on the RESHER dev clone, instead of one start for nine items.
  Escape hatch: `merge_floor:` still caps what merges, and a project that leaves `fallback_test_ms` out keeps 100 ms.
- `packages/gatehouse/lib/gatehouse/tests/lanes.ex`: every project's precommit plan on a seat that has no durations yet (a new clone or a new seat), with the same cost and escape hatch.
