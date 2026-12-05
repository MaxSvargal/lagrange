## Context

`preformat/3` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2438`) already formats the turn's files before the gate. The text steps are defined in `ops/lib/gates.ex` (task_ledger at `ops/lib/gates.ex:1022`) and run in `mix gatehouse.run precommit` after the build.

## Evidence

- MEASURED 2026-12-04 on 217, `gate_run` events of the last 24 h: 33 red_agent per-task checks, 23 of them failing only text steps, 23,533 s in all.
- Loop `6a8e0c20`, task 1.1: red on task_ledger and source_rules after 617 s, green after a repair and a further 1,697 s.
- Loop `dc460ede`, task 4.3: red on gate_tree after 458 s.

## Decisions

### D1. Run the steps by name on the changed files

`mix gatehouse.run precommit --only task_ledger,source_rules,gate_tree,text,format --files ...` with no compile. A step that needs a build is not in the list.

### D2. A finding is a repair of the same turn

The coder's session is still open, so the finding costs one short repair prompt instead of a full red check and a fix task.

## Risks

- A step that reads the whole tree may miss a finding when given only the changed files; the full check on the commit still catches it.
