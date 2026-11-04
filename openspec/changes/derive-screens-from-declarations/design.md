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

Grounding (2026-11-05) narrows "the same read". `LagrangeWeb.Interaction`
is a fixed `@interactions` list in `lagrange_web_kit`, its entry checks run
inline in the module body, and every entry's `selector` points at
`/probe/interaction`. A product's screens compile after `lagrange_web_kit`,
so they cannot join that list. The change extracts the per-entry checks
(one tier, a reason, forced `:confirmed` for listed effects) into a
function the screen verifier calls on each screen action, and exposes a
screen's entries through `LagrangeWeb.Screen.Info.interactions/1`. The
screen's own page, not the probe page, is where the `:screen` suite
presses (D5).

### D5. The surface suite is a new kind, not a new kit

A screen is one more renderer with declarations in
`LagrangeWeb.Surface.Test`, so its checks are keyed and counted the way
gate and refusal checks are (`verification/FR-029`).

### D6. Sequence

RESHER prototypes the declaration on two wave-0 screens (a flat reference
and a tree with a tab) before this change is approved; the prototype's
spec shape is the input to the first task. `lagrange_gen` moves in its own
change after this one is verified.

Not grounded on 2026-11-05: RESHER has no such prototype yet, so task 1.1
starts from the spec's entity list and is revised when the prototype
lands.

### D7. The router finds screens by their source, not by a list

`web-shell/FR-415/S1` forbids a second edit, and `web-shell/FR-417/S2`
needs a compile error naming both screens. The existing
`LagrangeWeb.Shell.Router.lagrange_routes/1` mounts product extensions it
reads from `Lagrange.Product.Info.extensions/1`, a list the product keeps.
A new macro, `lagrange_screens/1`, instead finds every module under the
router project's `elixirc_paths` whose source calls
`use LagrangeWeb.Screen`, compiles each with `Code.ensure_compiled!/1`,
records the files as `@external_resource` and answers
`__mix_recompile__?/0` true when the set of screen files changes. It checks
keys and paths across all screens before emitting one `live` route per
screen. A test passes `paths:` to point it at fixture sources.

Alternatives: a list of screens in the product declaration (rejected: a
new screen is then two edits); one catch-all route that looks the screen
up at run time (rejected: an overlap cannot fail compilation and `~p`
cannot verify a screen path).

### D8. Navigation from the router's list

The shell has no area list today. The header's `views` slot holds view
tabs, and `LagrangeWeb.Shell.UI.SideNav` already draws a two-level list
with one current entry. The navigation component renders one
`side_nav_group` per `area` and one `side_nav_item` per screen title, fed
by the list `lagrange_screens/1` compiled, so the routes and the menu
cannot disagree.

### D9. What the drawing adds to the kit

`LagrangeWeb.Format` has only `date/1` and `moment/1`. The change adds
`decimal/2` for money and quantities in the reader's locale, the Gettext
locale `LagrangeWeb.Live.LocaleHook` sets. `ash_phoenix` is in the lock
through `lagrange_admin_kit` but is not a `lagrange_web_kit` dependency;
the change adds `{:ash_phoenix, "~> 2.0"}`. The scenarios' fixture
resources use `Ash.DataLayer.Ets` with policies, so the web kit's tests
need no repo.

## Reuse record

- `LagrangeGen.RecordPages`: the record page's parts (fields, forms,
  `has_many` rows, boards) are the first spec of `card`; its generator is
  what this replaces.
- `LagrangeAdminWeb.LiveResource` and AshBackpex: examined; right for
  operators, refuses `:new`, `:edit` and `:delete` by design, so not the
  base for product screens.
- `LagrangeAdminWeb.ProductAdmin` DSL: word list reused.
- `LagrangeWeb.Format`: reused, gains `decimal/2` (D9).
- `LagrangeWeb.Interaction`: reused, its per-entry checks extracted into a
  function (D4).
- `live_optimistic`: reused as it is.
- `LagrangeWeb.Shell.UI.SideNav`: reused for the navigation (D8).
- `LagrangeWeb.Shell.Router.lagrange_routes/1`: examined; its extension
  list is a product edit, so screens get their own macro (D7).
- `LagrangeWeb.Surface.Test` (`lagrange_test_kit_web`, compiled in test
  only): reused, `:screen` added to its seven kinds.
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
