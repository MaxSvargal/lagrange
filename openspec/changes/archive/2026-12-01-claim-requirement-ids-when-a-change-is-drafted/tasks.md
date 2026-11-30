## 1. Drafting text

- [x] 1.1 Write `verification/FR-1381/S1` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/draft_ids_instruction_test.exs`, reading the `specs` instruction from `priv/openspec/schemas/lagrange/schema.yaml` and `usage-rules/skills/openspec-propose/SKILL.md`; red on the base. Then add the id rule to both. Verify S1. Oracle: a rule only in the skill fails the schema half, and one naming `id_next` without `--claim` fails both. {tokens: 15000}
  Verify: `mix test test/gatehouse/open_spec/draft_ids_instruction_test.exs` in packages/gatehouse_openspec, 1 passed; red on the base (specs instruction names no id_next).
  Fault-injection: dropped `--claim` from the schema line.
  Caught-by: verification/FR-1381/S1 ("specs_instruction names no --claim").

## 2. The renumber task

- [x] 2.1 Write `verification/FR-1382/S1` to `S3` first in `packages/gatehouse_openspec/test/mix/tasks/gatehouse_openspec_renumber_test.exs` over the `main` and lane fixture of `renumber_test.exs`; red on the base (no task). Then add `Gatehouse.OpenSpec.Renumber.change/3`, sharing the hand-back's collision, file and replace code, with ids from `IdNext.reserve/4`, and `mix gatehouse.openspec.renumber CHANGE [--base REF]`; add its row to the orchestrator's `references/tools.md`. Verify S1 to S3 and `renumber_test.exs`. Oracle: allocating with `IdNext.next/4` leaves the id unreserved and fails S1's reservation assertion; writing before the status check fails S2's "no file changes". {tokens: 50000}
  Verify: `mix test test/mix/tasks/gatehouse_openspec_renumber_test.exs test/gatehouse/open_spec/renumber_test.exs` in packages/gatehouse_openspec, 7 passed; S1 to S3 red on the base (no task).
  Fault-injection: allocated with `IdNext.next/4` in `Renumber.change/3`.
  Caught-by: verification/FR-1382/S1 (the reservation assertion).

## 3. Gates

- [x] 3.1 Run `openspec validate claim-requirement-ids-when-a-change-is-drafted --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs} {tokens: 5000}
