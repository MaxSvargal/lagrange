## Why

`Gatehouse.Tests.ItemMerge` (`packages/gatehouse/lib/gatehouse/tests/item_merge.ex:34`) merges small items up to a directory's time floor and reads nothing about memory. The lane runner then kills the merged lane at the RSS cap (`testing/FR-904`). Browser test files are short and heavy, so the merge that saves a BEAM start packs them into one lane past the cap, and the gate fails with no test red (MEASURED, `## Evidence`).

## Evidence

- 2026-11-23, Reelsberry prepush on host 217, run `20261123T043047Z-76920`: 15 selected files, predicted 20 s, merged into `test-r0-1of3+3`, 14 of them Playwright journeys, at `--max-cases 4`. The lane was killed at 5484 MB RSS against the 4096 MB cap.
- The earlier run `20261123T042159Z-54215` on the same tree: one lane of 18 files killed at 4394 MB.
- The recorded peaks are kept per directory (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:616`), and Reelsberry's umbrella runs every lane from the root, so one peak stands for every file.
- Unblocked by hand: Reelsberry's loop row on 217 sets `GATEHOUSE_LANE_RSS_CAP=8192`, which leaves the next heavier merge to fail the same way.

## What Changes

- The runner records each lane's peak RSS against its test files, as it records their durations.
- `ItemMerge` stops adding an item to a bin when the bin's predicted peak, from those records, would pass the lane cap less a margin. An item with no record counts the directory's peak.

## Non-Goals

- Changing the cap's default or the kill.
- Sizing `--max-cases` by memory.

## Impact

`packages/gatehouse` (`Gatehouse.Tests.ItemMerge`, `Gatehouse.Tests.Lanes`, the durations store).

## Consumers

- Reelsberry on host 217: its browser journeys split into lanes under the cap, and the row's raised cap can go (`packages/gatehouse/lib/gatehouse/tests/item_merge.ex`).
  Cost: one or two more BEAM starts in a run that selects many browser files.
  Escape hatch: `GATEHOUSE_LANE_RSS_CAP` on the row, as now.
- Axonn and Lagrange: no change while their merged lanes stay under the cap (`packages/gatehouse/lib/gatehouse/tests/lanes.ex`).
