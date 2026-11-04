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
