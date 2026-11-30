## Context

`Gatehouse.Tests.Lanes.affected_lanes/4` predicts each file's time (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:2109`: recorded time, else tests times `Prediction.per_test/2`), cuts the files into items, then `ItemMerge.merge/2` (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:2143`) packs the items below a per-directory floor into one BEAM (`testing/FR-1331`). A seat that never ran the tests has no records, so every prediction is a count of tests times a guess, and the guess is what gets packed.

## Evidence

- `packages/gatehouse/lib/gatehouse/tests/prediction.ex:17`: `@fallback_test_ms 100`; `:61-69`: `per_test/2` returns the median of the recorded tests of the directory, else of the store, else this constant; `:75-79`: `fill/4` gives an unrecorded file its test count times that number.
- `packages/gatehouse/lib/gatehouse/tests/item_merge.ex:35-54`: `pack/2` splits only by `ms < floor`; `:70`: `combine/1` already concatenates each part's `check.missing`, so the files with no record are known to the merge and unused by it.
- `packages/gatehouse/lib/gatehouse/tests/settings.ex:80-81`, `:111-112`, `:165-166`: `item_floor` and `merge_floor` are the neighbouring keys under `tests:`; a new key follows the same three places (struct default, `@keys` default, `build`).
- resher@0b49d85e:`openspec/changes/227-bound-merged-test-items-on-a-seat-without-durations/design.md`, `## Evidence` (log lines 465, 480, 489, 501-503 and 540, 552 of gate log 524cfbe1-precommit-5e94f84): 29 items of 14 to 16 files predicted at 6 s each, nine merged into `test-10of29+8` (139 files, 24 without a record), the seat stopped at 3600 s. The recorded sums of the dev clone for the same items are 2138 s, 1894 s and 1753 s against 54 s predicted.
- resher@0b49d85e:`openspec/changes/227-bound-merged-test-items-on-a-seat-without-durations/design.md`, D3: (a) an item whose files all lack a record is not merged, (b) the fallback per test is a product setting, about 1500 ms for RESHER (6219 s over 4213 tests, RESHER 220 design.md).
- resher@0b49d85e:`openspec/changes/227-bound-merged-test-items-on-a-seat-without-durations/tasks.md`, task 2.1 (this request) and task 3.1 (waits for it, then drops `merge_floor`).

## Decisions

- D1. In `pack/2`, an item is unrecorded when every file of its `check.files` is in `check.missing`. Such an item goes to the `large` side (left as it is) before the floor test. The item's own files are compared, not the group's `missing` list, because `check.missing` of a lane may name files of a sibling item. An item of recorded and unrecorded files is not unrecorded; it merges by its predicted time.
- D2. The step report gets one line, `N unrecorded items left unmerged`, printed with the plan, so a seat without durations says why it starts more BEAMs. No other report line changes.
- D3. `fallback_test_ms` is a key of `tests:` with default 100 (today's constant), kept as a positive integer by `Settings.get/1`. `Prediction.per_test/2` takes the value as its last argument and uses it in both fallback branches; `Lanes` passes `settings.fallback_test_ms`. A default equal to the constant keeps every project's plan as it is.
- D4. No lower bound is chosen for the number: RESHER measures about 1500 ms and sets it itself; Lagrange keeps 100 ms for projects that did not measure.

## Risks

- A seat with no durations starts one BEAM per unrecorded item instead of one for several. RESHER 227 measured 116 to 147 s per start on its dev clone, which is the price of a plan that cannot run past the wall time; the records of the first run end it.
- The unrecorded rule hides nothing from `testing/FR-1332`: that floor still bounds recorded items.

## Open questions

- Whether an item of mostly unrecorded files (all but one recorded) should also stay alone. This draft says no, to keep D1 a plain test; RESHER 227 does not ask for more.
