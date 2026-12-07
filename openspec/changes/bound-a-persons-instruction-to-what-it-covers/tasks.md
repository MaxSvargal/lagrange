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

- [ ] 3.1 Write `verification/FR-9139/S1` and `S2` first in `packages/gatehouse/test/gatehouse/readonly_person_rule_test.exs`. Then replace `person?/2` in `Ceilings.by_person/3` with the per-rule check of design D3. Verify that file, `readonly_approval_commit_test.exs` and the ceiling tests pass. {tokens: 20000}

## 4. The commit-msg rule

- [ ] 4.1 Write `verification/FR-9140/S1` first in `packages/gatehouse/test/gatehouse/message_check_approved_by_test.exs`. Then add `approved_by_by_hand` to `Gatehouse.MessageCheck` and its row to `priv/refusal_fixes.tsv`. Verify that file and `refusal_person_path_test.exs` pass. {tokens: 10000}
