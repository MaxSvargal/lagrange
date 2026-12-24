## 1. Sync and read

- [ ] 1.1 Write `coding-loop/FR-575/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/staging_one_verdict_test.exs`, with the seat store a directory the sync reads through a stub command; both are red on the base, where the local red holds and the load red is final. Then add the sync of design D1 and the `ungraded` record of D3 to `Lagrange.Loop.Staging`. Oracle: a read that takes the first row of a tree holds S1; a class check on the step name alone grades a code red as `load`. {tokens: 80000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/staging_one_verdict_test.exs test/lagrange/loop/staging_test.exs` green, S1 and S2 red on the base.

## 2. The wait line

- [ ] 2.1 After 1.1, write `coding-loop/FR-576/S1` first in the same file, then change `red/1` to carry the row. Oracle: a line built from the head alone passes nothing of S1's source. {tokens: 80000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/staging_one_verdict_test.exs` green.

## 3. Figures and gates

- [ ] 3.1 Before 1.1 lands, count the trees the RESHER and Lagrange staging steps held as red in the week before while the host stream had an `ok` row for them, and record the figure under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figure and the command are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard}
- [ ] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate read-one-prepush-verdict-per-tree-at-staging --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
