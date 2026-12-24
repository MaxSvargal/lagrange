## 1. The id mode

- [ ] 1.1 Write `verification/FR-9106/S1` to `S3` first in `packages/gatehouse_openspec/test/mix/tasks/gatehouse_openspec_renumber_id_test.exs`, on a tmp git repository built like the `main` and lane fixture of `renumber_test.exs`: a base with an approved change holding `fixture/FR-200`, and a branch that archives its own holder of the same id, adds it to the living spec, an SCR of another change, a script and a test tag, plus a base line naming `fixture/FR-2000`; red on the base (`--id` is an unknown switch). Then add the id mode of design D1 to D4 to `Gatehouse.OpenSpec.Renumber` and `--id`, `--to` to `mix gatehouse.openspec.renumber`, and its row in the orchestrator skill's `references/tools.md`. {tokens: 60000} {tier: standard}
  Fault-injection plan: replace in whole files instead of added lines (D1); S1's "every line the base wrote is unchanged" fails. Second: drop the writers of D4; S1's index and lock comparison fails.
  Oracle: S1 compares the index and the lock with what `ArchiveIndex.render/1` and the lock writer produce on the result tree, not with a recorded text, so a text edit that happens to match today still fails when a row's order differs; S2 asserts `git status --porcelain` is empty, so a refusal after a partial write fails.
  Verify: `mix test test/mix/tasks/gatehouse_openspec_renumber_id_test.exs test/mix/tasks/gatehouse_openspec_renumber_test.exs test/gatehouse/open_spec/renumber_test.exs` in packages/gatehouse_openspec; S1 to S3 red on the base, the existing renumber tests unchanged and green.

## 2. The leftover pass

- [ ] 2.1 After 1.1, write `verification/FR-9107/S1` and `S2` first in the same file: S1 adds a scenario row naming `fixture/FR-200` to an approved change's `contract.yaml` on the branch; red after 1.1 (the task exits 0 and says nothing of the row). Then add the leftover pass and the collision check of design D5. {tokens: 35000} {tier: standard}
  Fault-injection plan: skip the second read and only run the collision check; S1 exits 0 and fails.
  Oracle: S1 asserts the exact `path:line` and the change name in the output and that the contract's bytes are unchanged, so a pass that edits the read-only contract to make the leftover vanish fails too.
  Verify: `mix test test/mix/tasks/gatehouse_openspec_renumber_id_test.exs` in packages/gatehouse_openspec; S1 red after 1.1 alone.

## 3. Gates

- [ ] 3.1 Run `openspec validate renumber-an-unlanded-id-everywhere --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Verify each exits 0 for this change. {no-behavior: gate runs} {tokens: 5000} {tier: standard}
