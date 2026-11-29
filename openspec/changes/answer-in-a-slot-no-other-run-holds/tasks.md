## 1. Answer slot owner

- [ ] 1.1 Write `coding-loop/FR-668/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/answer_slot_owner_test.exs` over a pool of 2 slots (1 for S2), a loop parked on one run and a second run of it answered inside the first run's answer turn; both are red on the base, where `restore_worktree/4` reuses the recorded slot while its owner file names the loop. Then make `restore_worktree/4` reuse the recorded slot only while no other run of the loop is `running`, and take a slot through `take_slot/4` otherwise. Verify S1, S2, `coding-loop/FR-587/S1` to `S3` and `coding-loop/FR-375/S1` to `S3`. Oracle: checking only the owner file runs the second turn in slot 1 and fails S1 and S2.
  Verify: `mix test` of answer_slot_owner, parked_slot, answer_worktree, answer_conflict, answer_fault, answer_resume_fault, overflow_answer, slot_wait, slot and reap_slots tests - 29 passed; S1 and S2 failed on the base (0/2: the second turn ran in slot 1 on its own branch and overwrote the first run's `lib/b.ex` with `second`).
  Fault-injection: `answer_holds?/3` ignored the loop's other runs (`|> then(fn _ -> true end)` in place of `Enum.empty?()`), the base's owner-file-only rule: 0/2.
  Caught-by: `coding-loop/FR-668/S1` (`assert_received {:second_turn, ^free, branch}`); `coding-loop/FR-668/S2` (`assert_received {:second, second, {:error, text}}`).

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check`, `openspec validate answer-in-a-slot-no-other-run-holds --strict` and `mix gatehouse.handback`. Verify that each exits 0. {no-behavior: gate runs}
  Verify: with `GATEHOUSE_BASE=server/main`, `mix precommit` green at tree ff8fc90bc4cf; `mix gatehouse.openspec.ids` 0 collisions; `MIX_ENV=test mix gatehouse.openspec.check` exit 0 after the approval (left: PersonFiles and ScrStatus findings of other changes, on server/main too); `openspec validate --strict` valid; `mix gatehouse.handback` passed its fast checks on the merged tree and left the heavy tiers to the host prepush, which runs in the next train.
