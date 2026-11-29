## Context

`rehearse-the-loop-through-injected-faults` adds a fault rehearsal as a
temporary safeguard. Its change records the owner decision of 2026-11-25
and an exit criterion measured by the vitals. This change is the removal
that criterion points to.

## Evidence

MEASURED 2026-11-25 on 130.17.17.61, report `~/orch/loopaudit-1125.md`,
lane loopaudit-1125: 789 hand acts in 7 days and 12 % of closed asks
closed by the loop, the faults the rehearsal injects (catalogue rows C2,
C3, C11, C12) each ended by a hand step. The rehearsal exists because of
that; this change applies only once those figures are gone. Nothing here
is measured after the exit criterion; the evidence window is named by the
retirement item the person accepts.

## Decisions

### D1 Start only after the person accepts the item

The change stays draft and is not started until a person has accepted the
item the loop opened under `coding-loop/FR-895`. The loop proposes and
never retires itself. The accepted item and its evidence window are cited
in the tasks of this change when it is approved.

### D2 The alternative kept open for the person: a weekly rehearsal

The item offers the person two answers, and this change records both:

- **Delete** (this change): remove the job, its fixtures and its spec
  requirements.
- **Keep a weekly low-cost rehearsal instead of deleting it**: run
  `rehearse --faults` once a week (about 30 min of one scratch host a
  week, against about 3.5 h a week nightly) as a standing regression check.
  Then this change is not started; a small change moves
  `coding-loop/FR-889` from each night to each week and drops
  `coding-loop/FR-895`.

The default recommendation is to delete, as the owner said; the weekly run
is the person's choice, not the loop's.

### D3 What is removed

The job (the `--faults` switch and the nightly second step), the code
(`Faults`, `Exit`), the scratch-host fixtures and the two test files, and
the three requirements. The records already written stay in the store.

## Risks / Trade-offs

- After removal a regression in a recovery is found by the vitals
  (`metrics --autonomy`) and not by a night's red; the weekly alternative
  in D2 trades 30 min a week for that earlier signal.
