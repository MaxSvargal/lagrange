## Context

The queue compares the base a train started on with main; any difference requeues. Most hotfixes touch few paths, and the trains in flight touch others.

## Decisions

- **D1. Path sets decide.** Changed paths of the hotfix (base to new main) against the union of paths of the train's merged entries; any common path, or a rename touching one, is shared.
- **D2. Rebase means merge.** The flight gets a merge commit of the new main, as `coding-loop/FR-956` allows; no force push.
- **D3. Fall back on doubt.** A failed merge, a path read that fails, or any shared path requeues with the reason `base moved`, as today.
- **D4. Record it.** One land-log row `flight_kept` names the old and new base.

## Evidence

- `~/orch/trainq/events.log:2984`: `REQUEUED train186-1129: train186-1129 base moved`; `:2992`: the same for train187-1129, after the 03:40Z hotfix.
- `packages/gatehouse/lib/gatehouse/base_refresh.ex:58`: the prepush base refresh prints "base moved to X: refreshed".

## Risks / Trade-offs

- [Disjoint paths with a semantic link] -> the train's final merge check and prepush still run on the merged tree; a red holds as before.

## Open questions

- Should a hotfix that adds only an `openspec/changes` dir count as shared with trains that touch `openspec/changes/archive/INDEX.tsv` (recommended: yes, bookkeeping paths are shared)?
