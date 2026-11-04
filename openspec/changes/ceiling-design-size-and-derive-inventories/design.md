## Context

A product's design (see proposal.md, Why) can do two jobs. It holds decisions, and it holds inventories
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
- **The default limit is 48 KB.** 40 KB sits 6% above Lagrange's largest
  open design (38,662 bytes); a limit that close to a measure is the
  zero-headroom ceiling that `give-every-ratchet-an-owner-and-an-end`
  (D5) records as breaking the next honest change. 48 KB leaves about a
  quarter. The limit is one value in `.gatehouse.exs`, owned by whoever
  owns that file, and no gate writes it, so it neither ratchets nor needs
  a kinds row.
- **The inventory task lives in `gatehouse_openspec`.** Its only consumer
  is a change's design, its markers sit in OpenSpec files, and its
  sources render from a product's Ash DSL, which `gatehouse_openspec`
  already depends on and `gatehouse` does not. If agent docs ever want
  inventories, the marker flow can move down beside `Gatehouse.Table`.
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

## Enforcement

The design measure is part of the `bytes:` step that
`mix openspec.check` and `precommit` already run, ending `warned` over the
limit. `mix gatehouse.openspec.inventory --check` is a step in
`mix openspec.check`, so a stale region is reported where a person reads
the other OpenSpec findings.

## Overlaps

Where a change already on `main` builds the same part, that change owns
it.

- `make-the-gates-agree` (`testing/FR-1007`) registers each generated
  file with one writer and fails a diff whose file differs from the
  writer's output; that change owns the drift step, so a design holding
  an inventory region is registered there with `mix
  gatehouse.openspec.inventory` as its writer, and `--check` stays the
  local command rather than a second gate step.

## Open Questions

None.
