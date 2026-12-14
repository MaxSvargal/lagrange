## Why

Two false refusals of the loop runner kept RESHER work stopped on 2026-12-13 and 2026-12-14.

- Every main-repair session ended `refused for gaming: readonly`: repair-main-0b98d42d4-1/-2,
  repair-main-fb10dff46-1/-2 and repair-main-a53727a75-1/-2. The turn reported `edited=false`; the front check on
  tree f6c178fa then read `failing=["readonly"] gaming=true findings=1`. `Lagrange.Loop.MainRepair.files/1` (`packages/lagrange_loop/lib/lagrange/loop/main_repair.ex`) wrote
  `openspec/changes/repair-main-SHORT-N/contract.yaml` into the runner's own commit on `repair/repair-main-SHORT-N`,
  and RESHER's `config/readonly_paths.txt` holds `openspec/changes/[^/]+/contract\.yaml$`. The guards diff the
  session's worktree against `main`, so the runner's file was the agent's edit. After two unlanded sessions
  `MainRepair` starts none, so a red main stayed red.
- `233-extract-ledger-engine-into-a-package` was refused as carried by f40dd4193fc7 "Roadmap: service billing goldens
  move from 233 to 234", and `214-load-only-the-tier-in-browser-and-storage-lanes` by 01a40b467bb8 "Apply mix format
  to files that landed unformatted on main". Each names its change in a `Change:` trailer with no `Task:` trailer
  while no task of it is ticked, which `coding-loop/FR-10011` counts as carrying the change
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/carried.ex`). Evidence: `design.md`, "Evidence".

## What Changes

- **`coding-loop/FR-10024`: only a landed commit naming an open task in a `Task:` trailer carries a change.** The
  no-task arm of `coding-loop/FR-10011` goes (SCR-001 of `refuse-to-restart-work-a-landed-or-handed-back-branch-holds`).
- **`coding-loop/FR-10025`: the generated repair change holds no `contract.yaml`, and a turn that edited nothing is
  never refused for gaming.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-10024, coding-loop/FR-10025 (added).

## Non-Goals

- The open repair items that already hold two failed sessions: they start again when a newer sha fails or a person
  acts, as `coding-loop/FR-2232` says.
- RESHER's own readonly bridge (`ResherGates.LoopGates`): it is product code.

## Metric

- Main-repair sessions refused for gaming with `edited=false`: 6 on 2026-12-13 to 14; target 0.
- Changes refused as carried by a commit with no `Task:` trailer: 2 on 2026-12-14; target 0.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/carried.ex`: `landed/2` drops the no-task arm.
- `packages/lagrange_loop/lib/lagrange/loop/main_repair.ex`: `files/1` writes no `contract.yaml`.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: `judge/8` refuses for gaming only an editing turn.
- The tests: `carried_test.exs`, `main_repair_test.exs`, `runner_task_gate_test.exs`.
