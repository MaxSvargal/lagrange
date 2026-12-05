## Why

On 2026-12-05 at 03:48Z the orchestrator started three Lagrange loops on the owner's Mac by hand (standing grant 14) because the loop host 217 ran at load 21 on 16 CPUs while the Mac ran at 2 to 4 on 14 cores; at 04:33Z it restarted them by hand on `46e4523dd`. The clone (`~/Documents/Projects/lagrange-macloop`), the loop root (`~/Documents/Projects/_loop`) and the logs (`~/Documents/Projects/macloop-logs`) were all set up by hand, and nothing bounds new starts by the Mac's load: at 04:57Z the Mac stood at load 20.98 on 14 cores with the owner's other sessions on it. Grant 14 asks for exactly this bound ("stops the local loop when it slows the owner's other sessions"), but it lives only in the orchestrator's judgement.

`coding-loop/FR-409` (`openspec/changes/connect-the-orchestrator-to-its-loop-hosts/specs/coding-loop/spec.md:95`) places change runs on a loop host first and allows the workstation only lanes; `coding-loop/FR-844` (`move-a-run-between-hosts-at-a-turn-boundary`) hands a slow run to a local lane, not a seat; `testing/FR-1433` answers whether new work may start on this machine but places nothing.

The owner approved this draft in chat on 2026-12-05: "Accept everything. Launch it."

## What Changes

- **`coding-loop/FR-2034`: a workstation declared a seat takes loop runs while its load is under its bound.** `hosts add local --seat --max-load-per-core F` (default 1.0) records the workstation as a loop seat in the person's hosts file of `coding-loop/FR-404`, with its loop root and the change runs it may hold (default 3). When the loop host's admission refuses a start, or its load per CPU is over its own ceiling, `mix lagrange.loop run CHANGE --host auto` starts the run on the workstation seat when the seat's one-minute load per core is under its bound and it holds fewer runs than its cap, and records a `lane` ledger entry with the reason and both load figures. Over the bound the seat takes no new run; a running run is never stopped by the bound. `hosts --json` lists the seat with its load, its bound and its runs.

## Non-Goals

- Moving a running run between hosts (`coding-loop/FR-844`).
- Admission of heavy gates on the workstation (`testing/FR-1433`, `admit-coders-and-agents-by-measured-load`); the seat reads the same load figure.
- Pushing from the workstation: pushes stay as standing grants 4 and 6 allow.
- Stopping running runs when the load rises; the bound only gates new starts.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2034` (added); it lets a declared workstation seat count as a loop host for `coding-loop/FR-409` while its load is under its bound.

## Metric

- Loop runs started on the workstation by hand, per day. Baseline: 6 on 2026-12-05 (three starts at 03:48Z, three restarts at 04:33Z). Target: 0. Falsified by a run started on the seat while its load per core was over its bound.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/hosts.ex`: the seat fields and its load read.
- The start path of `mix lagrange.loop run` (`packages/lagrange_loop/lib/lagrange/loop/commands.ex`): `--host auto`.
- New test `packages/lagrange_loop/test/lagrange/loop/hosts_workstation_seat_test.exs`.

## Consumers

- The orchestrator skill's placement rule (`coding-loop/FR-409`).
