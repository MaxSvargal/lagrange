# Tasks

Lane lgrun-1228 of 2026-12-28; see design.md for the evidence.

## 1. Resume an archived branch, keep a running slot

- [ ] 1.1 The preflight passes a change its own branch archived (`coding-loop/FR-12299`). Verify: `mix test test/lagrange/loop/finish_rerun_test.exs test/lagrange/loop/preflight_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/preflight.ex -- `run/2` validated every change again; the start was refused with "Unknown item"
  Caught-by: packages/lagrange_loop/test/lagrange/loop/finish_rerun_test.exs -- coding-loop/FR-12299/S1 the start checks pass a change its branch archived and its landing goes on the moved base
- [ ] 1.2 Only its holder takes a slot's tree away (`coding-loop/FR-12300`). Verify: `mix test test/lagrange/loop/lost_slot_test.exs` in packages/lagrange_loop and `mix test test/gatehouse/worktrees_prune_test.exs` in packages/gatehouse green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/slot.ex -- `placed?/2` read a failed git as not placed; the slot was removed and added again
  Caught-by: packages/lagrange_loop/test/lagrange/loop/lost_slot_test.exs -- coding-loop/FR-12300/S1 a git that fails for a moment removes no slot
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex -- `slotless/1` passed the profile on as it was; the rehearsal left slot 1 in the caller's pool
  Caught-by: packages/lagrange_loop/test/lagrange/loop/lost_slot_test.exs -- coding-loop/FR-12300/S2 a rehearsal takes no slot of its caller's pool
  Fault-injection: packages/gatehouse/lib/gatehouse/worktrees.ex -- `judge/4` looked for another marker; the clean slot was removed
  Caught-by: packages/gatehouse/test/gatehouse/worktrees_prune_test.exs -- coding-loop/FR-12300/S3 a clean slot of a loop's pool on a landed branch is kept
- [ ] 1.3 A run whose tree is gone goes on in a new one (`coding-loop/FR-12301`). Verify: `mix test test/lagrange/loop/lost_slot_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `switch/2` never looked for its tree; the run crashed in `bring_base/5` as run cd03bedb did
  Caught-by: packages/lagrange_loop/test/lagrange/loop/lost_slot_test.exs -- coding-loop/FR-12301/S1 a run whose slot was removed between two tasks ends converged
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/crashes.ex -- the pattern of a lost tree removed; the class was `change`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/lost_slot_test.exs -- coding-loop/FR-12301/S2 a crash in a tree that is gone is the platform's
