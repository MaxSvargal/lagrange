## Context

The rule that code moves into declarations exists in ADR 0012 and in
RESHER's sketches for screens and invariants. No measure follows it.
`Gatehouse.Complexity` already parses every package, keeps a ceiling per
package and reports without blocking.

## Decisions

- **Rows in `complexity.ceiling`, not a new step.** Alternative: a
  `declarations` step with its own ceiling file. That would add a second
  parse, a second file kind for `Gatehouse.Bookkeeping` and a second
  `--write` in `gatehouse.fix`, so it is rejected.
- **A ratio, not two counts.** Two counts would both rise as the product
  grows, and the row would need raising, which `--write` refuses. A ratio
  can stay flat while the product grows.
- **Declarations from `use`, not from compiled introspection.** This
  matches `Gatehouse.Codemap`: every fact comes from source, and no compile
  is needed. Alternative: `Spark.Dsl.is?/2` on compiled modules. That is
  exact, but it needs a compile in the gate, so it is rejected.
- **Lines are non-blank lines.** This matches the other line counts in the
  step.

## Reuse record

- `Gatehouse.Complexity`: its per-package walk, its report shape and its
  `--write` that only lowers.
- `Gatehouse.SourceCache`: parsed source for the `use` scan.
- `Gatehouse.Bookkeeping` already merges `**/complexity.ceiling` as a keyed
  kind (`.gatehouse.exs:40`). No change is needed there.

## Risks / Trade-offs

- **A wrapper DSL hides `use Ash.Resource`.** RESHER's resources `use
  Resher.Resource`. Mitigation: the setting names the wrapper.
- **The ratio rewards splitting one resource into two.** Mitigation: the
  row is a report, and review sees the split.
- **The first value is today's.** A product starts on its current ratio,
  not on a target.

## Open Questions

- Should LiveView lines get their own ratio against screen declarations,
  once screens are declared?
- Is rounding down to whole lines precise enough, or should the rows hold
  one decimal?
