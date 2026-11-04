## Context

See proposal.md, Why. Three shapes exist: generated page code
(`lagrange_gen`), AshBackpex pages for operators (`lagrange_admin_kit`),
and hand-written product LiveViews. The framework already owns the parts
a declaration composes: `LagrangeWeb.Format`, `LagrangeWeb.Interaction`,
`live_optimistic`, the shell's panes and router call, and the surface
suite registry.

## Goals / Non-Goals

Goal: a product reference screen is a 30-60 line declaration and one test
line; the platform's generator writes declarations, not pages. Non-goals:
see the proposal.

## Decisions

### D1. Draw at run time, do not generate

One LiveView reads the screen's spec on mount and draws it. A change to the
common look is one edit. Alternative: generate code (`lagrange_gen`,
`mix ash_phoenix.gen.live`); rejected, because generated pages drift from
each other and from the generator the day after they are written.

### D2. The screen lives in a web module, not on the resource

`use LagrangeWeb.Screen, resource: R`. An extension on the resource would
be shorter and couple the domain to the web. Alternative rejected for that
reason.

### D3. Vocabulary shared with `ProductAdmin`

`page` and `section` keep their `ProductAdmin` meaning; `list`, `card`,
`tab`, `block` and `action` are new words. `ProductAdmin` is not rebuilt on
the screen DSL in this change; whether it should is an open question.

### D4. Tiers from the declaration

An action's tier defaults by its kind: an action with `confirm` is
`:confirmed`; an update or create without it is `:acknowledged`; a screen
may name `:optimistic` and then must give `live_optimistic` its
reconciliation. `LagrangeWeb.Interaction` today lists Studio's
interactions at compile time; the screen DSL adds its own actions to the
same conformance read rather than a second registry.

### D5. The surface suite is a new kind, not a new kit

A screen is one more renderer with declarations in
`LagrangeWeb.Surface.Test`, so its checks are keyed and counted the way
gate and refusal checks are (`verification/FR-029`).

### D6. Sequence

RESHER prototypes the declaration on two wave-0 screens (a flat reference
and a tree with a tab) before this change is approved; the prototype's
spec shape is the input to the first task. `lagrange_gen` moves in its own
change after this one is verified.

## Reuse record

- `LagrangeGen.RecordPages`: the record page's parts (fields, forms,
  `has_many` rows, boards) are the first spec of `card`; its generator is
  what this replaces.
- `LagrangeAdminWeb.LiveResource` and AshBackpex: examined; right for
  operators, refuses `:new`, `:edit` and `:delete` by design, so not the
  base for product screens.
- `LagrangeAdminWeb.ProductAdmin` DSL: word list reused.
- `LagrangeWeb.Format`, `LagrangeWeb.Interaction`, `live_optimistic`:
  reused as they are.
- `LagrangeWeb.Surface.Test`: reused, one kind added.
- `AshPhoenix.Form`: the form for each action.
- `ash_admin`: examined; operator tool with its own look, rejected for
  products for the same reason as AshBackpex.

## Risks / Trade-offs

- [One LiveView makes an error in one screen look like an error in the
  mechanism] → verifiers name the screen and entry; a `mix` task lists
  screens with their source modules.
- [Less layout freedom] → the three ways out; a product counts screens that
  took the third way and reviews the number.
- [Performance of a generic list on large tables] → the list reads through
  Ash with keyset pagination; measured before approval.

## Open Questions

- Should `ProductAdmin` pages become screens, so operators and products
  share one drawing, or stay apart?
- Default tier for an update without `confirm`: `:acknowledged` or
  `:optimistic`?
- Does a document frame (lines, totals, "create from") belong in this DSL,
  or stay a product's own block until a second product posts documents?
