## 1. Following the reds (target: reds held before the gate ends)

- [ ] 1.1 Write `coding-loop/FR-1552/S1` first in `packages/lagrange_loop/test/lagrange/loop/early_reds_test.exs`, with a scripted gate that appends `lane_red` events and blocks; it is red on the base. Then add the follower of design D1 to `Lagrange.Loop.Gate.check/4`. Verify S1. Oracle: a follower that reads the events only after the gate returns fails S1. {tokens: 40000} {tier: standard}

## 2. Batches (target: at most 3 coder resumes per red gate)

- [ ] 2.1 Write `coding-loop/FR-1553/S1` to `S3` first in the same file, with a scripted coder; all are red on the base. Then add the batch of design D2 and the `early_reds` settings. Verify S1 to S3 and the repair scenarios of `coding-loop/FR-377`. Oracle: a batch that closes per red fails S1. {tokens: 60000}

## 3. A safe tree (target: no edit reaches a tree under test)

- [ ] 3.1 Write `coding-loop/FR-1554/S1` first; it is red once 2.1 sends batches on every route. Then gate the batch on the route of design D3. Verify S1. Oracle: a batch started on a route here fails S1. {tokens: 30000}

## 4. Merging the verdicts (target: 2 minutes from first red to repair start on a seat)

- [ ] 4.1 Write `coding-loop/FR-1555/S1` first; it is red on the base. Then add the merge of design D4. Verify S1. Oracle: a merge that drops every file the repair touched, green or not, fails S1's variant with a red scoped check. {tokens: 40000}

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate repair-a-gates-reds-in-batches-while-it-runs --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
