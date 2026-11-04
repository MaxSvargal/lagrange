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
- **Lines are non-blank lines.** Corrected on 2026-11-05: this does not
  match the other line counts in the step. `modules_over_400` and
  `functions_over_40` measure spans, first line to last with blanks
  included, and a function's span leaves heredocs out. The ratio counts
  every non-blank line of each file in `lib/**/*.ex` and
  `test/**/*.{ex,exs}`, the globs `scan_tree/2` already walks, because it
  measures how much code a package holds, not how long one unit is. The
  unit is the ratio's own and is named in the step's report.
- **The scan records every `use`; the measure filters.** `SourceCache`
  keys a scan by the scanning module's source hash and the file, not by the
  settings. A scan that kept only the configured targets would serve a
  stale count after `declarations:` changed. So the scan records each
  `use` target per module, resolved through the file's aliases, and the
  measures filter by the setting.
- **An exact module, outside `quote`.** Grounded on RESHER's `lib` on
  2026-11-05: 38 files hold `use Resher.Resource` or `use Ash.Resource`,
  one of them the wrapper `lib/resher/resource.ex`, whose `use
  Ash.Resource` sits inside a `quote`. Skipping `use` inside `quote` gives
  37 declarations, the proposal's number. The same tree holds 84 `use
  Ash.Resource.*` lines (changes, validations, preparations, action
  implementations, calculations) that a prefix match would count, so the
  match is exact.
- **Rows come from what was measured.** `findings/1` iterates the fixed
  `@rows` with `Map.fetch!`, and `lower/2` adds every missing name in
  `@rows`. Both would write or demand a ratio for a package with no
  declarations (`testing/FR-1016/S2`) and divide by zero. Both iterate the
  rows the package measured instead, and the six existing rows are always
  measured, so nothing changes for them.
- **A new row takes the complexity kind's headroom.** This change depends
  on `give-every-ratchet-an-owner-and-an-end`, whose writer sets a limit
  row to `min(old row, measure + headroom)` from its kinds table. The two
  rows are rows of the complexity file and take its kind; this change adds
  no headroom of its own.
- **Zero declarations keeps an old row silent.** A package that once had
  declarations and now has none keeps its rows in the file and gets no
  finding: there is no measure to compare. Rejected: deleting the rows,
  because `--write` only lowers and a deleted row would be re-added at a
  new value the day a declaration returns.

## Reuse record

- `Gatehouse.Complexity`: its per-package walk, its report shape and its
  `--write` that only lowers.
- `Gatehouse.SourceCache`: caches each file's scan, keyed by the scanning
  module's hash, so extending the scan invalidates old entries with no
  migration.
- `Gatehouse.Complexity`'s existing alias resolution in its walk: reused to
  resolve a `use` target.
- `Gatehouse.Bookkeeping` already merges `**/complexity.ceiling` as a keyed
  kind (`.gatehouse.exs:40`). No change is needed there.

## Risks / Trade-offs

- **A wrapper DSL hides `use Ash.Resource`.** RESHER's resources `use
  Resher.Resource`. Mitigation: the setting names the wrapper, and the
  wrapper's own `use` inside `quote` is not counted.
- **The ratio rewards splitting one resource into two.** Mitigation: the
  row is a report, and review sees the split.
- **The first value is today's.** A product starts on its current ratio,
  not on a target.

## Open Questions

- Should LiveView lines get their own ratio against screen declarations,
  once screens are declared?
- Is rounding down to whole lines precise enough, or should the rows hold
  one decimal?
