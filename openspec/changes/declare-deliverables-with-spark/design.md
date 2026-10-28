## Decisions

- **A Spark section with entities, not a new DSL.** The `flow` and
  `deliver` entities map one to one.
- **`verify!/3` stays public.** It is used at run time against the start
  form, and the verifier calls it for the static part.

## Reuse record

- Spark, as `Lagrange.Product` uses it, is reused.
- `verify!/3` is reused inside the verifier.

## Enforcement

The existing `agents/FR-489` tests, which live in axonn and Reelsberry, pass
unchanged. A new test shows that
a wrong placeholder fails compilation.

## Risks / Trade-offs

- **A compile error replaces a run-time error for a product with a bad
  declaration.** That is the intended effect. Reelsberry's declaration
  compiles today.
