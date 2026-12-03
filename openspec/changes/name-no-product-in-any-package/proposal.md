## Why

A package that names a product cannot serve a second one. Lagrange
packages name Axonn's concepts today: on 2026-12-03 `packages/*/lib`
held `axonn`/`Axonn`/`AXONN` in 17 files, `Studio` in 26, `Conversation`
in 4 and `Variant` in 2, and lowercase `studio` in 58. The only rule
that guards names, `old_names`, matches `~r/axonn/i` and nothing else,
and `engine_names_no_product_word` reads atoms in the engine alone.

Axonn's draft `hold-the-core-to-its-fitness-gates` (task 0.1, its D2
part 1, `axonn@f3157eb6e:openspec/changes/hold-the-core-to-its-fitness-gates/design.md:28`) asks Lagrange for this rule; `keep-the-core-compact` (task 3.1,
its D3 `product_names`) names this draft.

## What Changes

- **`product_names` (`gates/FR-1580`).** A source rule over
  `packages/*/lib`, `config` and `priv` that fails on a word from a list
  in `.gatehouse.exs` (`product_words`: `axonn` in any case, `studio` in
  any case, `Conversation`, `Variant`, word-bounded) on a line no
  baseline row covers.
- **A baseline that only shrinks.** `ops/baselines/product_names.tsv`
  starts with today's findings, one `file<TAB>word<TAB>reason` row each;
  `mix fix` removes a row whose file no longer names its word, and a new
  row fails unless its reason has a kept prefix (`persisted:`,
  `generated-app contract:`, `window:`).
- `engine_names_no_product_word` reads the same list.

## Non-Goals

- Renaming the 94 files that name a word today: the rule stops new ones; the rows go as their
  owners move them (`keep-the-core-compact` 4.6 for studio naming).
- The module budget: `cap-each-package-budget`.
- The secret salt: `rename-the-tenant-secret-salt-by-dual-read`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `gates/FR-1580`.

## Consumers

- Axonn: D2 part 1 of its `openspec/changes/hold-the-core-to-its-fitness-gates/design.md` is met by this rule; it keeps its own rule over
  its apps.
- Reelsberry: a word list it can extend for itself.

Cost: one source rule and one baseline file.
Escape hatch: a baseline row with a kept reason.

## Impact

- `ops/lib/gates/source_rules/product_names.ex` (new),
  `ops/lib/gates/source_rules/old_names.ex` (its `packages/` lines move
  to the new rule), `ops/lib/gates/source_rules/core.ex`,
  `.gatehouse.exs`, `ops/baselines/product_names.tsv`.

## Evidence

Read on Lagrange 46282fbd4c and Axonn `deploy-axonn-with-the-framework-scripts`, 2026-12-03.

| What | Where |
|---|---|
| Axonn asks for the rule | `axonn@f3157eb6e:openspec/changes/hold-the-core-to-its-fitness-gates/design.md:28` to `:37`, `axonn@f3157eb6e:openspec/changes/hold-the-core-to-its-fitness-gates/tasks.md:3` |
| Lagrange names this draft | `openspec/changes/keep-the-core-compact/tasks.md:41`, `design.md` D3 |
| `old_names` matches only `axonn` | `ops/lib/gates/source_rules/old_names.ex:18` |
| The engine word check | `ops/lib/gates/source_rules/core.ex:325` |
| Today's counts | `git grep -lw <word> -- ':(glob)packages/*/lib/**'` per word |
