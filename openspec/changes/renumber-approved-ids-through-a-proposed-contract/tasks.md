## 1. Renumber through the proposed contract

- [ ] 1.1 After `hand-back-a-lane-after-a-trial-merge` 2.3 lands, write `verification/FR-1108/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/renumber_test.exs` over fixture trees; S1 is red while `verification/FR-1031/S2` fails the trial merge. Then renumber approved and in-progress changes by design D1. Verify S1, S2 and `verification/FR-1031/S1`. Fault-injection plan: write the renamed rows to `contract.yaml` as well; S1's byte-for-byte assertion fails. Oracle: a renumbering that skips the queue item passes the file assertions, so S1 asserts the queue item.

## 2. Ids-only approval

- [ ] 2.1 After `remove-the-places-agents-get-stuck` 3.3 lands, write `verification/FR-1109/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_test.exs`; S1 is red with no `--ids-only`. Then add `:ids_only` to `Gatehouse.OpenSpec.Approve` and `--ids-only` to its mix task by design D2 and D3. Verify S1 to S3 and the existing approval tests. Fault-injection plan: compare the two contracts after deleting every `id:` line; S2's changed `test:` path still fails, but a map that renames one id to an unrelated one passes, so S1's fixture holds two scenarios and asserts each maps by its heading. Oracle: an approval that ignores the actor passes S1 and S2 and fails S3.
- [ ] 2.2 (attended) Record the person's decision on `hand-back-a-lane-after-a-trial-merge` SCR-001: if accepted, its owner regenerates `verification/FR-1031/S2` to defer to `verification/FR-1108`; if refused, this change narrows to in-progress changes and says so in its proposal. Verify `openspec validate hand-back-a-lane-after-a-trial-merge --strict`. {no-behavior: a person's decision recorded; no logic}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate renumber-approved-ids-through-a-proposed-contract --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
