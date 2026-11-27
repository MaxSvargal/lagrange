## Context

A train red is classed from the prepush log: `real` starts a culprit search and holds entries; `environment` reruns. The class
`environment` exists for lost connections, the seat wall and load timeouts; it was not taken for rstrain41 because the log held
many ExUnit failures, not one environment line.

## Decisions

- **D1. Pattern plus pressure, never one alone.** Timeouts and checkout errors alone can be a real deadlock of one file; pressure alone says nothing about this run. Both, over three or more shards and five or more files, class the run harness.
- **D2. Failures that are assertions veto the class.** One assertion failure in a file outside the timeout set keeps the red real; the culprit search then runs on that part.
- **D3. One calm rerun.** The rerun waits on `deployment/FR-1586` admission; a second harness red is held for a person with the evidence, not rerun again.

## Evidence

- Lane brief of gapdrafts-1127 (2026-11-27), item C: train rstrain41, 56 ExUnit timeouts and DBConnection checkout errors, 19 unrelated files, 8 of 8 shards, memory PSI `full avg60` 48% at 14:01Z on 178.
- `openspec/changes/count-a-vm-ceiling-halt-as-the-trees-red/specs/verification/spec.md` (`verification/FR-1585`): the ceiling halt stays a tree red.
- `openspec/changes/eject-a-landings-culprit-by-its-failing-tests/specs/coding-loop/spec.md` (`coding-loop/FR-1586`): the search this class skips.
- `packages/gatehouse/lib/gatehouse/tests/lanes.ex:2434`: the `LANE FAILED (137)` line that a ceiling halt shares with an OOM kill.

## Risks / Trade-offs

- [A real deadlock under pressure is classed harness once] -> the calm rerun fails again and is held with its evidence (D3).
