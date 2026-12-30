## Why

The gate stops a step that has printed nothing for 900 s
(`testing/FR-9173`, `packages/gatehouse/lib/gatehouse/gates.ex:354`) and does
not look at the load of the machine. On an overloaded host a sound step is
silent that long, and the gate reports it red.

MEASURED 2026-12-30 on the check host, in the proof of tree 65938f8d: load
112.96 over the ceiling 96, and the steps `boundary.packages` and `gettext`
stopped for their silence. Neither had a finding. A false red hides the real
ones of the same proof and starts a repair of nothing.

## What Changes

- **`testing/FR-12211`: a step's silence is four times as long under
  overload.** The gate already samples the load for the overload rerun
  (`testing/FR-1349`). When the highest load over the silence reached the
  seat's ceiling, the step is stopped after four silences, not one. A step
  that hangs is still stopped, at the latest after an hour.

## Metric

`false_silence_stops`: the steps a proof of `main` stops for their silence
with no finding. 2 in the proof of 65938f8d, target 0.

## Impact

`packages/gatehouse` (`Gatehouse.Gates`, `Gatehouse.Gates.Overload`). No
product change.
