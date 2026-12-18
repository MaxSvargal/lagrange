## Evidence

- RESHER loop on 178, 2026-12-18 09:38Z, change 17-build-ledger-engine:
  `gate_run` exit 75, class `harness`, cause `admission`, then
  `finish_gate passed:false failing:[] findings:[]` and `finish_parked`
  "the finish gate failed: ; log: ...". The log
  `/home/gate/loops/_loop/gates/2c80f291-precommit-6607c96.log` ends with one
  "a _build link of DEP points at a file that is missing; run: mix
  gatehouse.worktree.warm SLOT --from SIBLING" line per dependency, the text of
  `Gatehouse.OpenSpec.Warm.describe/1`.
- Same change, task 7.4 at 09:19Z: `File.CopyError` on
  `deps/phoenix/priv/templates/phx.gen.live/core_components.ex.eex`,
  permission denied; the deps are gate:loopers, files 0644, and runs use other
  accounts. The lane that wrote this change met the same error compiling its
  own worktree as another account.

## Decisions

- The finish keeps its gate once, heals, grades once more, then requeues: the
  watch's host backoff (`coding-loop/FR-015`, 10 min doubling to 60) paces the
  retries, so no new timer or table is added. A `finish_requeued` event on the
  loop is the marker the watch already reads beside `orphaned`.
- A task gate keeps `coding-loop/FR-1926`'s retry and machine park, which
  `Lagrange.Loop.MachineParks` retries; it only gains the heal before its retry.
- The sweep reads only open `finish:%:finish_gate` items, so it is bounded by
  the open inbox, and closes each it requeues, so it runs once per park.
- Ids were taken by hand above the highest claim on origin because
  `id_next` could not compile in the lane's worktree (the deps fault above);
  they were claimed afterwards.

## Forward review

### Related changes

`land-a-loop-change-on-its-precommit` (lane lgland-1218) changes the landing
and orphan resume in the same files; this change touches only the finish
gate's harness branch, the watch's requeue marker and seeding permissions.

### Options

Two-way door: the requeue is a marker event and a watch clause, removed by a revert. Parking with an orchestrator ask (today) needs a person; retrying in a loop in
the run holds a slot; requeuing through the watch's existing backoff holds
nothing. The last was taken.

### Load and time budget

One extra gate run per harness verdict, then at most one loop per backoff
step (10, 20, 40, 60 min).

### Complexity

One module of four functions, two clauses in the runner, three lines in the
watch, one function in `Lagrange.Loop.Warm`.

### Resource bounds

The sweep reads open finish items and the `finish_parked` events of their
changes only. `Warm.share/1` walks one seed, changing only entries that lack
a bit.

### Recursion and re-entry

A requeued loop finishes like any other; a second harness verdict requeues
again with a longer backoff. The alert key keeps one open `harness:` item.

### Failure and degraded mode

A heal that fails leaves the gate's second verdict to decide; a chmod on an
entry another account owns fails silently and the converge's share task
repairs it.

### Security and tenancy

Group write is granted to the loop group only, on loop-owned seeds and
units; no tenant data is touched.

### Public interface

`Lagrange.Loop.HarnessVerdict` (internal tier), `Lagrange.Loop.Warm.share/1`,
the runner's `:heal` option.

### Observability

Events `harness_heal` and `finish_requeued`; one open orchestrator item keyed
`harness:finish:CHANGE`.

### Second and third step

A task gate's second harness red could requeue the same way instead of a
machine park; the watch could close the `harness:` item once the change
finishes.
