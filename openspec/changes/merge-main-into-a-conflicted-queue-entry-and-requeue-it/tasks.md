## 1. Driver merges in the lander (`coding-loop/FR-1623`)

- [ ] 1.1 Write `coding-loop/FR-1623/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_conflict_test.exs` over a temporary bare base with a union merge driver registered for one path; S1 is red on the base (held entries stay held). Then add the merge-and-requeue step after `form/3`, the `conflict_merged` land-log row and the `land: [conflict_merge:]` key. {tokens: 55000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/land_conflict_test.exs` green (run on the check host).
  Fault-injection: requeue at the tail instead of the old place (caught by S1); drop the entry's options (caught by S1); push a merge that still has conflict markers (caught by S2); merge without the drivers registered (caught by S1).
  Caught-by: `coding-loop/FR-1623/S1`, `S2`, `S3`.

## 2. Resolver lanes (`coding-loop/FR-1624`)

- [ ] 2.1 {after: `coding-loop/FR-904` and `coding-loop/FR-911` are built} Write `coding-loop/FR-1624/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/steward_conflict_test.exs` over a fake lane starter and fake lane reports; all are red on the base. Then add the grouping, the brief template, the start under the grant and the requeue by ancestry. {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_conflict_test.exs` green (check host).
  Fault-injection: one lane per entry instead of per group (caught by S1); requeue a head that does not descend from the base (caught by S2 with a second fixture); start a lane without the grant (caught by S3).
  Caught-by: `coding-loop/FR-1624/S1`, `S2`, `S3`.

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate merge-main-into-a-conflicted-queue-entry-and-requeue-it --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
