## Decisions

- **Compiler, not parser.** Remote calls through `alias`, `import`,
  `defdelegate` and macros resolve in the manifest; a parser sees only the
  qualified names it can spell. The manifest is written by the compile
  `precommit` already runs.
- **Product callers from the canary.** The canary already checks out each
  product at Lagrange HEAD; its compile writes the product's manifest.
  Without a canary checkout, `product` rows keep their class from the last
  run and are reported as unverified, never reclassified as dead.
- **Diff-only rule.** Judging only added lines keeps the rule silent on
  today's code, which the baseline already holds.

## Edge cases

| case | handling |
|---|---|
| a caller lands in the same diff | counted; the rule reads the compiled tree, not the diff's callers |
| `apply/3`, Oban worker by name, Spark DSL reference | `callback` via `@impl` or `callbacks:`; else `@doc false` |
| a function only a product calls and the canary is absent | `product`, unverified, kept |
| `defdelegate` | the target is called through the delegate; the delegate is classed by its own callers |
| macro-generated functions (`use`) | classed by the behaviour; not judged by the added-lines rule |

## Enforcement

Tests keyed `testing/FR-305/S1`-`S3`, `testing/FR-306/S1`-`S3`.
