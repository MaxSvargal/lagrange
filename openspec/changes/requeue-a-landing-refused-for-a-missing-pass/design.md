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

## Forward review

### Related changes

`requeue-a-gate-the-harness-failed` (`coding-loop/FR-10177`, FR-10178) owns
the requeue, the `harness:` item and the sweep this change extends with one
more refusal; `land-on-precommit-and-prove-main-after` owns the trunk
pre-push that reads the pass.

### Options

Two-way door: a ledger row, one runner clause and one sweep clause, removed by
a revert. Running a second precommit after the merge would repeat the land
grade on the same tree; recomputing the writer's verdict inputs in the hook
reaches into Gatehouse's verdict rules. A ledger row of the graded tree was
taken.

### Load and time budget

No extra gate run: one appended line per landing. A requeued landing costs
one land grade per backoff step (10, 20, 40, 60 min).

### Complexity

One function in `Lagrange.Loop.Land`, one clause and one function in the
runner, one filter clause and one marker in `Lagrange.Loop.HarnessVerdict`.

### Resource bounds

The sweep reads open finish items only, with the reason test in the query;
the ledger grows by one line per landing, as a person's `mix precommit` does.

### Recursion and re-entry

A requeued change lands like any other; a second refusal requeues again with a
longer backoff, and the sweep's `landing: no_pass` marker keeps a park from
being swept twice.

### Failure and degraded mode

A ledger write that fails is ignored: the push then meets the hook and its
refusal requeues, so nothing is lost and nothing parks for it.

### Security and tenancy

The row is written only when M's tree is the tree the land grade passed; no
tenant data is touched.

### Public interface

`Lagrange.Loop.Land.land/5` may return `{:error, :harness, check}`; the
event `finish_requeued` may carry `landing: no_pass`.

### Observability

`land_conflict`, then `finish_requeued` with `landing: no_pass`, and one open
orchestrator item keyed `harness:finish:CHANGE` naming the refusal line.

### Second and third step

Gatehouse could key a verdict's `inputs` on what the reading checkout can
reproduce, so a seat's pass counts in the base checkout without a ledger row.
