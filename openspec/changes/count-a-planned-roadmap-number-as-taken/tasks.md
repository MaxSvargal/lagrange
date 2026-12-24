## 1. The check

- [ ] 1.1 Write `verification/FR-1413/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/change_numbers_test.exs` over trees in a temp dir; S1 and S3 are red on the base, which answers no collision. Then add `Gatehouse.OpenSpec.ChangeNumbers`, the `roadmap:` key and the sixth shape of `Gatehouse.OpenSpec.Ids` with its line in `describe/1`, the task's fix key and its refusal text. Oracle: a reader that skips the roadmap passes S3 and fails S1; one that compares numbers alone, not names, fails S2; one that reads every cell of a row fails S2 on its dependency column. Fault-injection plan: drop the archive from the holders (caught by S3), read the second cell (caught by S1), match a row to a change by number (caught by S1). {tokens: 60000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/change_numbers_test.exs test/gatehouse/open_spec/ids_test.exs` green, S1 and S3 red on the base.

## 2. The allocator

- [ ] 2.1 After 1.1, write `verification/FR-1414/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/change_number_next_test.exs` over a bare remote and two worktrees of one clone in a temp dir; all are red on the base, whose `id_next` refuses `--change`. Then add the mode, the `change/NNN` keys and the end of a reservation the base declares. Oracle: an allocator over the directories alone prints 233 in S1. Fault-injection plan: leave the roadmap out of the taken numbers (caught by S1), skip the reservation rows (caught by S2), answer 01 for an unnumbered tree (caught by S3). {tokens: 60000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/change_number_next_test.exs test/gatehouse/open_spec/id_next_test.exs test/gatehouse/open_spec/id_reservation_test.exs` green.
- [ ] 2.2 After 2.1, name `mix gatehouse.openspec.id_next --change` in the proposal instruction of `packages/gatehouse_openspec/priv/openspec/schemas/lagrange/schema.yaml` and in the lane protocol skill's "Requirement ids" section, with the assertion in `packages/gatehouse_openspec/test/gatehouse/open_spec/draft_ids_instruction_test.exs`. Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/draft_ids_instruction_test.exs test/gatehouse/open_spec/lane_protocol_ids_test.exs` green. {tokens: 15000} {no-behavior: instruction text; graded by the test} {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate count-a-planned-roadmap-number-as-taken --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
