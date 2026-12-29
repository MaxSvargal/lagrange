## Context

`affected_lanes/4` sets the serial lane's count to
`min(serial_partitions(partitions), @machine_global)` and cuts each rank's
machine-global files into that many items. The queue starts any item a
slot frees for, so nothing in Gatehouse bounds how many database servers
run at once; products bound it by folding items before the run.

## Decisions

- D1. The count is `table.machine_global_partitions/0` when exported, else
  2. Gatehouse reads it through the existing `call/4` helper, the way it
  reads `held/2`.
- D2. The at-once bound lives in the queue: a machine-global item starts
  only while fewer than the count run. The rest of admission is unchanged.
- D3. Items keep the `-<i>of<n>` names Gatehouse gives them, so the
  prediction record and the miss line read the same names.

## Evidence

217 check host, Axonn prepush logs (tests-research-1126, axonn report,
section 1 item 2): hosting-1125d predicted `r2-1of2 1438 s, r2-2of2 1438 s`;
the folded lanes held 35 and 41 files against 1 and 3; ticks from 2521 s
to 5101 s show only `axonn-machine-global-r0-2of4` with 14 idle cores.
The lanes ran 2.5 to 3 times their prediction, and no prediction-miss line
named them, because the fold renames `-1of2` to `-1of4`. Push 1125j
(2026-11-25) showed the same lane alone from about 3400 s past 4500 s.

