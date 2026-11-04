## Context

`SpecRefs` already resolves backticked module names in specs against the
tree. The derived roadmap already computes each change's dependency
closure and reports a dangling dependency (`verification/FR-1012`).

## Decisions

- **The adder is the contract's `resources:`.** It is the one place a
  change says, in structure, which modules it creates. Prose mentions
  are only read as uses, never as definitions, so a sentence cannot
  create a dependency.
- **Uses are every backticked module in the change's artifacts**, plus
  each contract relationship's `destination:`. A name the tree defines
  is not a use of another change.
- **Reachable, not direct.** A dependency reached through another
  dependency is enough; the finding asks for the smallest fix, the
  adding change itself.
- **Two adders are a finding of their own.** Two open contracts adding
  one module is a conflict a person settles; the check names both and
  adds nothing.

## Reuse record

- `Gatehouse.OpenSpec.SpecRefs` for module names and their resolution.
- The roadmap's dependency closure (`verification/FR-1011`).
- The status check and `--fix` (`verification/FR-1010`).

## Risks / Trade-offs

- **A module named only as an example** creates a finding. The change
  writes it in a fenced block, which `SpecRefs` already skips.

## Enforcement

A status check finding, tested per scenario.

## Open Questions

None.
