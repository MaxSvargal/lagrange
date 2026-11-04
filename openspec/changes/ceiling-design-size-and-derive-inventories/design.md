## Context

A RESHER design does two jobs. It holds decisions, and it holds inventories
of resources, attributes, actions and screen elements. The inventories go
stale as soon as the code moves, and they make up most of the size. Lagrange
already has generated regions (`gates`, `ash-derived`, `codemap`) and a byte
report for specs.

## Decisions

- **One limit, not per-file rows.** Rows suit living specs, which persist.
  A design is removed when its change is archived, so a row would go stale
  every time. Alternative: `docs:` paths with `openspec/changes/*/design.md`.
  That also runs the rule-paragraph check on designs, so it is rejected.
- **Report, never fail.** This matches `testing/FR-059`. Alternative: block
  over the limit. A large but correct design would then stop a commit,
  which is worse for the person writing it.
- **Inventory sources are registered modules.** A source implements
  `render(opts) :: String.t()` and runs in `dev`. Alternative: a fixed set
  of renderers inside the package (resources, actions). That would make the
  package depend on every product's DSL, so it is rejected.
- **The region pattern is shared.** `DocRules` and `ObligationLock` each
  hold their own region regex today (`doc_rules.ex:33`,
  `obligation_lock.ex:23`). Both gain `inventory`. A shared constant is a
  candidate if a third region kind appears.

## Reuse record

- `Gatehouse.OpenSpec.SpecBytes`: its measure and report shape. Designs are
  added as a second input.
- `Gatehouse.Bookkeeping`: not used here, because a single limit has no
  stale rows.
- `Gatehouse.Table` and `Gatehouse.Codemap`: their marker, replace and
  check flow, which `inventory` copies.
- axonn `openspec.ash.sync.ex`: a renderer that can register as a source.

## Risks / Trade-offs

- **Designs move tables into regions to pass the report.** Mitigation: a
  region is generated, so it cannot be hand-edited without `--check`
  catching it.
- **The source runs product code in `dev`.** It runs in the same env as
  `openspec.ash.sync`.

## Open Questions

- What default limit should a generated product get? 40 KB is just above
  Lagrange's largest open design.
- Should the inventory task live in `gatehouse` beside `Table`, since docs
  could use it too, or in `gatehouse_openspec`?
