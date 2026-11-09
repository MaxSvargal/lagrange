## Why

`keep-model-data-in-region` reported two limits on 2026-11-05 that fail
in opposite directions. Both still hold on `main`:

- **An unknown cloud region stops the whole product, residency or
  not.** `Lagrange.ModelAccess.Providers` maps only the us and eu
  regions it lists, plus `global`
  (`packages/lagrange_model_access/lib/lagrange/model_access/providers.ex:34-46`).
  `check_regions/0` runs as a boot check and fails on any other
  `AWS_REGION` or `CLOUD_ML_REGION` (`providers.ex:122-134`). A product
  on Bedrock in `ap-northeast-1` or `ca-central-1` that declares no
  residency booted before that change and does not boot now. That
  contradicts the same requirement's promise that such a deployment
  resolves "exactly as before" (`model-access/FR-063`, scenario S2
  against its body). Refusing the boot fails the person for a defect
  the platform can tolerate.
- **The in-region adapter spends with no ceiling.** The OpenAI-compatible
  model is "not priced"
  (`packages/lagrange_model_access/lib/lagrange/model_access/catalog.ex:15-17`).
  `Catalog.price/2` returns `nil`, and the `:api` loop adds zero for it
  (`packages/lagrange_model_access/lib/lagrange/model_access/api.ex:381`).
  So neither `max_budget_usd` (`api.ex:242-247`) nor a run's spending
  bound ever sees a call to that binding. A flow that calls it again and
  again spends with no ceiling. That is a wrong charge the platform
  cannot see.

This change comes after `keep-model-data-in-region`, which owns
`model-access/FR-063` and the adapter it amends. It also comes after
`park-a-flow-on-a-spent-bound`, whose run spending bound the estimate
must reach.

## What Changes

- **An unmapped region warns and keeps booting.** The binding gets no
  jurisdiction. Without a residency it resolves as before. With a
  residency it is never chosen, so no data goes to an unknown place.
  The boot log and `mix lagrange.doctor` name the region.
- **An unpriced model is priced, or priced high.** A deployment can set
  the adapter's price per million tokens in its environment. Without
  one, each call counts at the dearest price in the catalog and is
  marked estimated, so budgets and caps hold.

## Non-Goals

- Adding regions to the map. The map grows when a product binds one.
  An unmapped region no longer needs it.
- Billing a tenant from an estimated price. Metering keeps the real
  token counts, and the estimate only bounds spending.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `model-access`: modifies `model-access/FR-063`; adds
  `model-access/FR-070`.

## Impact

- `packages/lagrange_model_access`: `Providers.check_regions/1` becomes a
  warning, the resolver's residency filter drops a binding without a
  jurisdiction, and `Catalog.price/2` falls back to the deployment's
  price or the dearest one.

## Consumers

- axonn, Reelsberry, RESHER: none bind an unmapped region or the
  adapter today. Cost: none. Escape hatch: set
  `OPENAI_COMPATIBLE_USD_PER_MTOK` to the provider's real price.
