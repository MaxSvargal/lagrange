## Evidence

- The five gate logs named in the proposal, read-only, on dev1 under `/home/dev1/loops/_loop/gates/`.
- `lagrange@fc93b5d25:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2455` (the harness-fault ask).

## Decisions

- One rerun, not a loop: a red that survives a merge of the base is the run's own or a new base red, and a person reads it.
- The match is on the gate's printed text ("on the base branch", "free 0 of"), read by `Lagrange.Loop.Gate`, so the check is one place.
