## Context

`LoadAdmission.admit?/3` holds a new turn while the load net of steal is
over `load_per_core` times the cores
(`packages/lagrange_loop/lib/lagrange/loop/load_admission.ex:33`).
`coding-loop/FR-618` adds a second hold at the seat's ceiling on the
five-minute load; `coding-loop/FR-859` scales the first by the loop's own
share. Neither is built on main.

## Evidence

Read 2026-11-25T16:02Z on 130.17.17.61 as dev2: `/proc/loadavg` read
`48.73 51.05 52.46` on 16 cores (`nproc`). Lane `dedupe-1125` grouped the
gate-wait and seat changes of main and of the lane, draft and land branches
not merged into main (`~/orch/dedupe-1125.md`); this draft is its owner
question on turn admission. The draft `keep-the-gate-seat-honest` was
retired in the same commit, superseded by the approved
`admit-every-gate-run-through-one-seat`.

## Decisions

### D1 The hold reads the bound's figure

The ceiling hold takes the figure `admit?/3` computes for the bound, not a
second reading of the machine, so a share that does not read falls back to
the machine load in both places at once.

### D2 Spawns keep the machine

An orchestrator spawn is not a loop unit and has no own share; its check
(`coding-loop/FR-619`) keeps the seat's five-minute load.

## Risks / Trade-offs

- A host saturated by other work admits the loop's turns. The turns mostly
  wait on the model; their gates go to the check host.
