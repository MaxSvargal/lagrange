## Why

The integration cards in a product's organization settings show each
catalog item's name, summary and the explanation of each key and
setting. Those texts live in Lagrange, in the item files of
`lagrange_ai` and `lagrange_payments`, and Lagrange ships no template
for them. Axonn's `studio/FR-189/S1` (the chrome reads in one language)
fails on them: its `green-the-suites-on-the-placement-pin` notes
(`axonn@f3157eb6e:openspec/changes/green-the-suites-on-the-placement-pin/tasks.md:116`) that
the cards show Lagrange's catalog texts in English, translated today
only by Axonn's own `AxonnWeb.IntegrationMessages`, which builds its
msgids from the catalog at compile time. Reelsberry has no such module,
and a new or changed item text reaches no product's translator.

The owner decided where translations live (SCR-001 of
`ship-russian-translations-as-a-locale-package`): Lagrange ships `.pot`
templates and no translated text, and each product carries its own.
This change gives the catalog texts a template like every other
Lagrange message.

## What Changes

- **An `integrations.pot` per item package (`platform/FR-345`).** Each
  Lagrange package that ships catalog items ships
  `priv/gettext/integrations.pot` with every item's name and summary,
  each secret's `needed_for` and each setting's `describes`, trimmed,
  in the `integrations` domain, each with its item file as reference.
- **Kept current by the gettext gate.** A writer in `lagrange_gen`
  produces the template from the item files; the existing `gettext`
  gate step runs it with `--check` in each such package and fails on a
  stale template.
- **Checked in products by `platform/FR-211`.** A product's check
  already compares its catalogues with every `.pot` its Lagrange deps
  ship, so a new item text is reported untranslated in Axonn and
  Reelsberry alike.

## Non-Goals

- Translated text in Lagrange: SCR-001 keeps it in each product.
- Axonn's `AxonnWeb.IntegrationMessages`: it may read the same
  domain from its per-package catalogues; that is Axonn's change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: `platform/FR-345`.

## Consumers

- Axonn: `apps/axonn_web/priv/gettext/integrations.pot` on the integration
  cards; its `.po` files
  move under the per-package layout of `platform/FR-210`.
- Reelsberry: its translators see the catalog texts in its check.

Cost: one writer task and one gate hook.
Escape hatch: an untranslated text renders as Lagrange's English.

## Impact

- `packages/lagrange_gen/lib/mix/tasks/lagrange_gen.items.pot.ex` (new),
  `packages/lagrange_ai/priv/gettext/integrations.pot`,
  `packages/lagrange_payments/priv/gettext/integrations.pot`,
  `ops/lib/gates/runs.ex` (the gettext step).

## Evidence

Read on Lagrange 46282fbd4c and Axonn `deploy-axonn-with-the-framework-scripts`, 2026-12-03.

| What | Where |
|---|---|
| Axonn's open note on `studio/FR-189/S1` | `axonn@f3157eb6e:openspec/changes/green-the-suites-on-the-placement-pin/tasks.md:116` to `:120` |
| Axonn's own msgids from the catalog | `axonn@f3157eb6e:apps/axonn_web/lib/axonn_web/integration_messages.ex:14` to `:26`, 25 msgids in `apps/axonn_web/priv/gettext/integrations.pot` |
| The catalog reads Lagrange's item files | `axonn@f3157eb6e:apps/axonn/lib/axonn/design/catalog.ex:90` to `:106`, `:171` |
| Lagrange's integration items | `packages/lagrange_ai/priv/items/chat/item.yaml`, `packages/lagrange_payments/priv/item.yaml` |
| Owner: translations live in each product | `openspec/changes/ship-russian-translations-as-a-locale-package/scr/001-the-russian-text-lives-in-each-product.md` |
| Products check Lagrange's templates | `openspec/changes/ship-russian-translations-as-a-locale-package/specs/platform/spec.md:37` (`platform/FR-211`) |
| The gettext gate step | `ops/lib/gates/runs.ex:255`, `:319` |
