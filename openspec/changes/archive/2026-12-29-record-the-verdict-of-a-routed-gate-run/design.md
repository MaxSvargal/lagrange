## Context

Three paths run a gate on a seat: the detached `mix gatehouse.remote`
(`Remote.settle/3` records the verdict), `Lagrange.Loop.Gate`'s routed
precommit (records the verdict), and the heavy queue's attached
`Remote.run/2` (records only the commit ledger). The third is the one the
heavy queue uses for a routed prepush.

## Decisions

- **D1. Record only a green whole gate.** A red run on a check seat can be the
  seat's own fault (a lost database, a full disk); the staging check treats a
  red verdict as a hold until a new commit, so a seat fault would hold the
  loop. Only `ok` is recorded, as `Lagrange.Loop.Gate` already does for a
  routed precommit.
- **D2. Only on the tree this end sent.** The host prints the tree it
  checked; a different tree means the bundle or the host's checkout moved,
  and the pass is not this tree's.
- **D3. No verdict for `step:NAME`.** A step is part of a gate; a step's
  pass is not the gate's verdict, and readers list verdicts by gate.

## Risks / Trade-offs

- A verdict row now follows each green routed precommit and prepush: one
  more JSON line per run in `verdicts.jsonl`, the same as a detached run.
