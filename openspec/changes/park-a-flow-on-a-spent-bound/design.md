## Context

The engine bounds repairs and fails a run when the bound is spent
(`declaration.ex:114`). A gate already parks only its own run
(`pause.ex:10-15`), and escalation keeps a run alive
(`escalation.ex:112-128`).

## Decisions

- **Opt-in, per flow.** A spent bound means "a person decides" for a
  coding loop and "the build failed" for axonn's pipeline, so the flow
  says which. Alternative: the loop catches `:verification_exhausted` and
  starts a new run. Rejected: a new run loses the coder's session and the
  verdict a person needs.
- **A fresh bound on resume.** The person's decision is new input;
  counting it against the spent bound would park again on the first
  failure.

- **Who decides the gate is the caller's business.** The engine only
  needs the gate decided. In the coding loop a person decides it, or the
  runner does on the reviewer's verdict on a change request
  (`coding-loop/FR-035`), so a parked task can resume without a person
  when the request is accepted. The engine adds no actor rule for it.
- **The restart comes before the park.** The loop's ladder spends its
  repairs, then restarts the task once on the fallback model
  (`coding-loop/FR-004`), and only a failed restart spends the bound
  this requirement parks on. The engine sees one bound; the restart is a
  second coder step the loop's `send_back:` chooses, inside it.
- **The answer resumes the parked session, with no fork.** Deciding the
  gate resumes the step's own session with the answer
  (`resumes_role_session`), so the parked task keeps what it knew; the
  next task meanwhile runs in a fresh session of its own
  (`coding-loop/FR-033`). The owner's review (2026-11-05) first asked for
  a fork of the session on a park; it was cut, since nothing else
  continues in that session.

## Settled while building

- **`on_bound` sits beside `pipeline_name`.** It is a top-level option
  of the flow declaration, `:fail` by default, read by
  `Pipeline.repair/5` where the bound is counted. Only a step with
  `after:` checks has a bound, so only such a step can park.
- **The gate is the engine's `:bound_spent`.** Declared in
  `Lagrange.Engine.Declaration` beside `:verification_override`, so a
  flow parks without declaring a gate of its own. It does not expire:
  the risk below names a parked run as waiting on a person. Its actions
  are `:try_again`, which reruns the step, and `:stop`, which cancels.
- **The fresh bound is a carried count.** The gate's `awaited` holds
  `"forgiven_rounds"`, every round counted so far, and the rerun's input
  carries it like `"escalated_rounds"`; repair subtracts it, so the
  rerun is the first round of a new bound. `awaited` also holds the last
  verdict (`"verdict"`, the checks' carried values), the failures as
  text, the round trips and the bound.

## Reuse record

- Gates and asks, `Lagrange.Engine.Escalation`, the verdict a check
  already carries (`check.ex:27`).

## Risks / Trade-offs

- **A parked run never ends by itself.** Its gate waits on a person; the
  loop shows it in `status`, and the default stays terminal for flows
  that want an end.

## Enforcement

`engine/FR-561/S2` guards the default; S1 fails if the declaration is
ignored.

## Open Questions

None.
