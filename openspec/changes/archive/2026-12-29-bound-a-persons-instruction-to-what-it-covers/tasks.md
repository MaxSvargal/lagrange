## 1. Instruct bounds

- [x] 1.1 Write `verification/FR-9137/S1` and `S2` first in `packages/gatehouse/test/mix/tasks/gatehouse_instruct_test.exs`. Then check the staged paths against `--covers` in `Gatehouse.Instruct.record/4`, and refuse covers over contracts and specs. Verify the file passes. {tokens: 15000}
  Fault-injection: packages/gatehouse/lib/gatehouse/instruct.ex -- dropped the `covered/2` step from record/4
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_instruct_test.exs -- "verification/FR-9137/S1 a staged path outside the covers is refused"

## 2. Author and persons

- [x] 2.1 Write `verification/FR-9138/S1` and `S2` first in `packages/gatehouse/test/gatehouse/person_commit_author_test.exs`. Then add `%ae` and one shared author-and-persons check to `Base.instruction/3`, `Base.person_commit/3` and `Ceilings.person?/2`. Verify that file, `readonly_approval_commit_test.exs` and the test_integrity tests pass. {tokens: 20000}
  Fault-injection: packages/gatehouse/lib/gatehouse/person.ex -- listed_author?/3 stopped comparing the `Person:` email with the author
  Caught-by: packages/gatehouse/test/gatehouse/person_commit_author_test.exs -- "verification/FR-9138/S1 trailers by another author do not count"
  The test_integrity instruction and person fixtures now commit as the listed person `ana@example.com`, the author D2 requires.

## 3. One rule per person commit

- [x] 3.1 Write `verification/FR-9139/S1` and `S2` first in `packages/gatehouse/test/gatehouse/readonly_person_rule_test.exs`. Then replace `person?/2` in `Ceilings.by_person/3` with the per-rule check of design D3. Verify that file, `readonly_approval_commit_test.exs` and the ceiling tests pass. {tokens: 20000}
  Fault-injection: packages/gatehouse/lib/gatehouse/ceilings.ex -- opens?/3 let an instruction open every path, whatever its `Covers:`
  Caught-by: packages/gatehouse/test/gatehouse/readonly_person_rule_test.exs -- "verification/FR-9139/S1 an instruction does not open what it does not cover"
  Under D3 a by-name commit no longer opens `openspec/specs/**`. The draft `verification/FR-9121` fixtures in `readonly_person_test.exs` now carry an instruction rule whose `Covers:` names `openspec/specs/**`. Its S1 text, which names no rule, waits on its own draft change.

## 4. The commit-msg rule

- [x] 4.1 Write `verification/FR-9140/S1` first in `packages/gatehouse/test/gatehouse/message_check_approved_by_test.exs`. Then add `approved_by_by_hand` to `Gatehouse.MessageCheck` and its row to `priv/refusal_fixes.tsv`. Verify that file and `refusal_person_path_test.exs` pass. {tokens: 10000}
  Fault-injection: packages/gatehouse/priv/githooks/commit-msg -- the `Approved-By:` line check matched a key no message carries
  Caught-by: packages/gatehouse/test/gatehouse/message_check_approved_by_test.exs -- "verification/FR-9140/S1 an agent's commit with the trailer is refused"
  The commit-msg step is the `commit-msg` hook, which refuses the line as `commit_msg.approved_by_by_hand`. D4 says the person tasks bypass the hook, but only `mix gatehouse.instruct` does. `mix gatehouse.openspec.approve --commit` and `mix gatehouse.ceiling.raise` commit through it, so both now set `GATEHOUSE_PERSON_TASK=1`, which exempts their own trailer and keeps every other hook check. `commit_msg_repair_test.exs` covers the new key, as its table check requires.
