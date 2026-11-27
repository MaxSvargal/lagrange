## Why

`Gatehouse.Ceiling` halts a test or gate VM that passes its memory ceiling with status 137 and prints the ceiling, the
memory by kind and the five largest processes (`verification/FR-1179`,
`packages/gatehouse/lib/gatehouse/ceiling.ex:70`). The test lanes then print `LANE FAILED (137), full log at LOG`
(`packages/gatehouse/lib/gatehouse/tests/lanes.ex:2434`), the same line a lane killed by the kernel's OOM killer or a
SIGKILL from outside prints. The train queue cannot tell them apart and treats both as the host's fault: it requeues
the train, and an hour later the same tree halts again at the same place. The halt report does not help find the
holder either: it ranks processes by `Process.info(pid, :memory)` (`packages/gatehouse/lib/gatehouse/ceiling.ex:89`),
which leaves out the refc binaries a process references, so a VM whose memory is binary names none of its holders.

## Evidence

- RESHER trains rstrain35 and rstrain36 each halted a partition at the gatehouse VM ceiling of 8192 MB, with binary
  memory of 12.4 to 12.9 GB and process heaps of 0.5 GB, and the train queue logged REQUEUED-HARNESS for both with exit
  137, an hour per repeat (the orchestrator's log, 2026-11-27 06:45Z).
- The train queue bridge, read only as dev2 (/home/dev2/orch/trainq.sh, 2026-11-27): `harness_fault` counts a lane line
  ` FAILED (137), full log` as the host's when no partition has a test failing alone (line 239, with the comment on lines
  235 to 238), and `red_class` names any ` FAILED (137|124|75)` line `harness` (line 216). Both read the lane line the
  gatehouse prints.
- Lane rsmem-1127 (2026-11-27, report ~/lanes/rsmem-1127.md on the dev host): the RESHER halts are a seed-determined
  burst of several GB within one 500 ms sample; the same seed halted twice at the same point (35 dots, 8289 MB). A
  deterministic halt is the tree's, not the host's. The halt report's largest processes held a small share of the
  binary memory, so the holder was not found.

## What Changes

- **`verification/FR-1584`: the halt report ranks by held binary.** Beside the five largest by heap, the report names
  the five processes that reference the most refc binary bytes (the sum of `Process.info(pid, :binary)` sizes), each
  with its label, and the share of the VM's binary memory they reference.
- **`verification/FR-1585`: a ceiling halt is a red of the tree.** A test lane whose VM halted at the ceiling is
  reported `LANE FAILED (vm ceiling C MB, binary B MB), full log at LOG`, not `FAILED (137)`. The landing queue counts
  that line as a red of the tree (class `real`) and does not requeue it as a host fault; an exit 137 without the
  ceiling line keeps today's handling.

## Non-Goals

- Raising the ceiling or finding the RESHER holder; the report this change prints is the tool for that.
- Editing the train queue bridge; its owner adds the class with the line format named here. Its patterns stop matching
  the new line by themselves (` FAILED (137)` no longer appears for a ceiling halt).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1584` and `verification/FR-1585`.

## Metric

- Train requeues on a VM-ceiling halt: 0 (two on 2026-11-27, an hour each).

## Impact

- `packages/gatehouse/lib/gatehouse/ceiling.ex`: the binary ranking in `halt/2`.
- `packages/gatehouse/lib/gatehouse/tests/lanes.ex`: `report_side_by_side/3` reads the ceiling line from the lane log.
- Tests in `packages/gatehouse/test/gatehouse/`. Package `gatehouse`. No app, resource or new module.
