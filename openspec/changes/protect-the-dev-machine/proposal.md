## Why

Two dev-machine failures cost a run each and named the wrong cause. A prepush ran for minutes inside the shared heavy-run queue (`testing/FR-935`) and then failed `ops/test/platform/backups_container_test.exs` with "No space left on device", because the Docker VM had 807 MB free; nothing checked the disk before the first step. Separately, `.sobelow-skips` rows are fingerprinted by sobelow's `Finding.fingerprint/1` over `[type, vuln_source, filename, vuln_line_no]`, so inserting a line above a reviewed `binary_to_term` call turns it back into a finding, and the fix is to re-mark a line number nobody reviewed.

## What Changes

- **A heavy run refuses a full Docker disk up front.** Once it holds the machine's turn, a heavy run that uses Docker reads the Docker VM's free disk and refuses below a floor (3 GB, configurable), naming the free space, the floor and the cleanup command, before any step starts.
- **A Sobelow skip names the code it skips.** `mix sobelow` through Gatehouse reads skips from a table keyed by check, file and the flagged line's text, each with a reason. Moving the code keeps the skip; editing the flagged line ends it. The 13 rows in `packages/*/.sobelow-skips` move to the table, and a non-empty `.sobelow-skips` fails the step.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: the heavy run's disk precondition and how a Sobelow finding is skipped.

## Impact

- `packages/gatehouse/lib/gatehouse/heavy_run.ex`: the disk probe after the lock is held.
- `packages/gatehouse/lib/gatehouse/sobelow.ex`: reads sobelow's JSON findings and filters them against the skip table.
- `packages/*/.sobelow-skips`: replaced by `.sobelow-skips.tsv` per project.
- `.gatehouse.exs`: `heavy_run: [docker_free_floor: ...]`.
- Axonn: `apps/axonn/.sobelow-skips` (2 rows) and `SOBELOW-SKIPS.md` move to the table on its next pin bump.

## Non-Goals

- A memory floor, or reading exit 137 as out of memory. A later task, once the disk floor proves the shape.
- Pruning Docker from a gate. The refusal names the command; a person or agent runs it.
- Changing which Sobelow checks run or their threshold.

## Assumptions

- The Docker VM's free space is what `df` reports for `/` inside a container from an image the run already has, which on Docker Desktop is the VM's data disk.
- A heavy run "uses Docker" when the gate's step list includes a step tagged `docker:` or the label is a Molecule scenario or image build; a run without Docker skips the probe.
- Keying a skip by the flagged line's trimmed text is narrow enough; two identical flagged lines in one file share one row.

## Consumers

- Axonn: runs `mix prepush` and Molecule scenarios through `Gatehouse.HeavyRun` on the same machine, and keeps its own `.sobelow-skips`.
- Reelsberry: takes both through its pin; it has no skips today.

Cost: one probe call per heavy run; one table format and a JSON read in `Gatehouse.Sobelow`.
Escape hatch: `docker_free_floor: 0` in `.gatehouse.exs` turns the floor off; a skip row with a reason for any finding a team accepts.
