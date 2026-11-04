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
- **The default limit is 48 KB.** 40 KB sits 6% above Lagrange's largest
  open design (38,662 bytes); a limit that close to a measure is the
  zero-headroom ceiling that `give-every-ratchet-an-owner-and-an-end`
  (D5) records as breaking the next honest change. 48 KB leaves about a
  quarter. The limit is one value in `.gatehouse.exs`, owned by whoever
  owns that file, and no gate writes it, so it neither ratchets nor needs
  a kinds row.

- **A check of its own beside `SpecBytes`.** `Gatehouse.OpenSpec.DesignBytes`
  runs right after `SpecBytes` in the same `openspec` step, so the report
  lands where spec bytes do. Folding it into `SpecBytes` would mix a rows
  ceiling with a single limit in one module.

## Reuse record

- `Gatehouse.OpenSpec.SpecBytes`: its measure and report shape. Designs are
  added as a second input.
- `Gatehouse.Bookkeeping`: not used here, because a single limit has no
  stale rows.

## Risks / Trade-offs

- **A design over the limit stays.** The report names it on every run; a
  person decides whether to trim it.

## Enforcement

The design measure is part of the `bytes:` step that
`mix openspec.check` and `precommit` already run, ending `warned` over the
limit.

## Deferred

Cut by the owner's simplification review: `verification/FR-995`
(generated regions excluded from the measure) and `verification/FR-996`
(inventory regions, `mix gatehouse.openspec.inventory --check`, the
`inventory` marker in `DocRules` and `ObligationLock`). The Ash inventory
already lives in `openspec/specs/<cap>/contract.md` (`verification/FR-074`),
and `ash-derived` regions are already skipped (`doc_rules.ex:33`,
`obligation_lock.ex:23`).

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
