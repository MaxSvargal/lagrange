## Context

`Gatehouse.Report.proposals/4` groups ledger rows by `{gate, step}` and counts every `failed` or `warned` row in a 56-day window. `Gatehouse.Catches.record/4` writes a ledger row and a `gate_step` event per result, and each event carries `repo`, `sha` and `lane` from `Gatehouse.Events.context/2`. `Gatehouse.Gates.run_with_ledger/3` hashes the working tree once per run (`tree_hash/1`).

## Goals / Non-Goals

**Goals:** catches the report can rank steps by, and proposals in both directions.

**Non-Goals:** see proposal.md.

## Decisions

### D1. Source: events where they carry a lane, rows otherwise

The report reads `gate_step` events in the window. An event with `lane` and `tree` takes part in the per-lane counting of D2. A ledger row with no matching event (written before events existed), or an event with no lane, counts as today, one catch per `failed` or `warned` row. Nothing is counted twice: an event and its row share time, gate and step, and the row is dropped when its event is present.

### D2. Counting

Per `{lane, gate, step}`, ordered by time:

```
failed/warned … then ok on a tree not among the failures' trees  -> 1 catch
failed/warned … then ok on a tree among the failures' trees      -> 1 flake
failed/warned … then window ends                                  -> open (neither)
```

`unaffected`, `earlier` and `skipped` results are not results of the step in this sense and do not end a run. `environment` ends (`testing/FR-1059`) count as flakes, because the step said the fault was not in the change.

### D3. Promotion

The target gate's slowest step is the one with the highest median seconds among its steps' window rows. A step one tier down with two or more catches and a median no more than that slowest median is proposed "promote to <gate>". Otherwise the report prints `promotion would add <median − slowest> s to <gate>`. Two catches is the smallest count that is not a single event, and eight weeks of a lane loop gives most live steps far more. The threshold is printed with the report so the orchestrator can see it.

### D4. Enforcement

`verification/FR-1184/S1` to `S4` and `verification/FR-1185/S1` and `S2` in `packages/gatehouse/test/gatehouse/report_test.exs` and `events_test.exs`, over in-memory events and rows. The report changes no gate list, as `verification/FR-079/S1` already asserts.

### Reuse record

| Candidate | Use |
|---|---|
| `Gatehouse.Report.proposals/4` | Extended; output columns gain `flakes` and the promotion proposal. |
| `Gatehouse.Catches.record/4`, `gate_step` events | Extended with `tree`. |
| `Gatehouse.Gates.tree_hash/1` | Adopted; it is computed already. |
| `Gatehouse.Events` context (`lane`) | Adopted. |
| The flake ledger of `keep-one-flake-ledger-and-owned-quarantines` | Not reused: it holds test files, not steps. |

## Risks / Trade-offs

- [A lane that is abandoned after a failure leaves an open run] → it is neither a catch nor a flake, and the report prints the count of open runs per step so a step that only fails in abandoned lanes stands out.
- [Promotion lengthens precommit when two steps are promoted at once] → each proposal is against the current slowest step, and the orchestrator applies one at a time.

## Migration Plan

Additive to the report and to the event fields. Rollback is a revert.
