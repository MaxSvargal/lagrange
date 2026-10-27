# Product seams

The engine asks the product through behaviours a pipeline names in its
sections. Every callback is optional except `Invariant`'s: an absent one
does nothing, or takes the default the behaviour documents. Implement only
what the product needs.

| Section | Behaviour | Answers |
|---|---|---|
| `lifecycle module` | `Lagrange.Engine.Lifecycle` | pause, resume, end of a run, an expired gate, held briefs |
| `lifecycle restore` | `Lagrange.Engine.Restorable` | what a failed run applied, how to unwind it, its failures |
| `lifecycle invariants` | `Lagrange.Engine.Invariant` | rules across records, with safe repairs |
| `prompt module` | `Lagrange.Engine.PromptSource` | the inputs each role declares, size measures, named methods, answer fields, what the person said, links |
| `profile module` | `Lagrange.Engine.ProfileSource` | turn bounds, tools, the effort of a subject a role declares |
| `observe module` | `Lagrange.Engine.Observer` | the method worker and named methods, live registries for the admin map |

## Rules

- `run`, `stage` and `gate` handed to a callback are the engine's rows.
  Read them; never write them. Change engine state only through the
  callback's answer.
- `scope` is the person's tenant scope (`Lagrange.Scope`). Pass it on to
  every tenant-scoped call.
- A seam module must not read its pipeline at compile time.
