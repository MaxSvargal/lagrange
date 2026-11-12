## Context

`Runner.session_for/3` keeps the current session while
`Batch.refusal/5` and `Batch.over_budget/3` admit the next task, and
starts a new one otherwise. The cap it passes is
`st.config[:batch_tasks]`. `Status.metrics/1` already groups closed tasks
by session size (`kind_figures/2`).

## Decisions

### D1. The arm is chosen by the ordinal of the session in the run

A new session takes arm `one` when the count of coder sessions the run
has started is even and `config` when odd, so the two arms see
consecutive tasks of one run and the same mix. The count lives in the
runner's state. A hash of loop and task would be restart-proof but gives
no balance over a short run.

### D2. The arm only changes the cap

An `one` session passes cap 1 to `Batch.refusal/5`; a `config` session
passes `batch_tasks`. Nothing else in batching changes.

### D3. Arm figures come from `closed` events

`Status.metrics/1` groups the `closed` events that carry an `arm`, over
all of them, and reports per arm the count and the means of `tokens`,
`cost_usd`, `first_pass` and `repairs`.

## Reuse record

- `Batch.refusal/5` cap argument, `Status` `share/2` and `mean/1`.
- Considered and not used: a hash of loop and task for the arm (D1).

## Enforcement

- `coding-loop/FR-254`: `test/lagrange/loop/batch_arms_test.exs`.

## Risks / Trade-offs

- [Ramp-up paid twice as often while rotation is on] the flag is off by
  default and a host turns it off when the figures are in.

## Migration Plan

None. Old events carry no `arm` and are left out of the arm figures.

## Open Questions

None.
