## 1. Code

- [x] 1.1 Write `coding-loop/FR-1952/S1` first in `packages/lagrange_loop/test/lagrange/loop/slot_test.exs` (tag it to skip where `/proc` is missing), then stop the slot's processes in `Lagrange.Loop.Slot.switch/3` before the reset. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/slot.ex -- drop the `stop_inside(path)` call at the top of switch/4 (planned; the lane ran no tests)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/slot_test.exs -- "a process a dead loop left writing in the slot is stopped before the clean"

## 2. Gates

- [x] 2.1 Run the gates for `lagrange_loop`. {tokens: 5000}
  Fault-injection: openspec/changes/clear-a-slot-of-a-dead-loops-processes/tasks.md -- none, a gate-run task changes no behavior
  Caught-by: openspec/changes/clear-a-slot-of-a-dead-loops-processes/tasks.md -- not applicable, the gates it names are the check
