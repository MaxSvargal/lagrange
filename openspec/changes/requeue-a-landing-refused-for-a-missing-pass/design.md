## Evidence

- RESHER loop DB events of 195-make-controls-web-native-first, 2026-12-19:
  `finish_gate` passed 04:08 on tree 79cef652; `base_merged` 05:43; at 06:17
  `land_conflict` and `finish_parked` "the landing failed: ... precommit has no
  recorded pass on 6d251ece...; run `mix precommit` on a clean tree at it, or
  import a pass ...".
- `/home/gate/loops/resher/.git/gatehouse/verdicts.jsonl` rows 186 and 187:
  `precommit` `ok` on tree 2fe0d72c at 06:16:32 and 06:16:35, `inputs`
  20c58b0f.... `git rev-parse 6d251ece^{tree}` is 2fe0d72c. So the land grade
  passed on M's tree and recorded it, and the hook still found no pass.
- `Gatehouse.Verdicts.fetch/3` drops a row whose `inputs` differs from the
  reader's `inputs/2` (`gates/FR-1594`), which digests the reading checkout's
  `mix.lock`, settings, compiled `:gatehouse` code and judging knobs. The hook
  reads in the base checkout, not in the seat or the lane that graded, so a
  difference there hides a true pass.

## Decisions

- The pass goes into the base checkout's ledger, a row keyed by M and its tree
  (`Gatehouse.Gates.passed?/3`, `ledger_pass?`), which no `inputs` digest
  filters. It is written only when M's tree is the graded tree, so it states
  what the land grade proved. The grade already runs on the merged tree
  through the finish gate's seat path; no second gate run is added.
- A failed write of the ledger refuses nothing: the push then meets the hook,
  and its refusal requeues.
- Only a refusal naming "has no recorded pass" is the harness's; any other
  refused push keeps the park.
- The sweep reads open `finish:%:land:%` items whose reason holds the text, in
  the query, and marks its `finish_requeued` with `landing: no_pass`, so a
  change is swept once, as the reviewer's `unknown` already is.
- Gatehouse's verdict inputs are left as they are; a reader that recomputes the
  writer's digest is a wider change than this lane's.
