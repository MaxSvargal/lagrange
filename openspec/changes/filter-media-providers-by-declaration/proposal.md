## Why

A product can be bound by law or contract on which provider may receive a person's
data. `Lagrange.ModelAccess.Media` routes a modality to one configured binding and
sends the request. Nothing can leave a provider out, and a route holds one binding,
so there is nothing to fall back to. `ProviderInputs.urls` presigns object keys
shaped `<tenant_id>/assets/<id>`, so a provider also receives the tenant's id in
every input URL.

The first consumer is Reelsberry, whose slice E cannot use a real provider for
personal data until this exists.

Depends on: none.

## What Changes

- A route may name an ordered list of providers for a modality. One binding stays
  valid.
- A release may name a filter module. The gateway asks it before every request and
  takes the first provider it allows.
- When none is allowed, the caller gets the sentence an unconfigured modality gets
  today. Nothing is estimated, reserved or sent.
- A filter that raises counts as a refusal.
- Operators are told which modality and provider was left out, once per node, and
  a boot warning names a provider the filter refuses outright. The release still
  starts.
- A provider receives only its request. Input URLs carry an opaque key with no
  tenant id.

## Non-Goals

- Classifying data. The caller states a data class, and the filter reads it.
- A product DSL entity. Principle XIII.5 and ADR 0012 rule 2 keep this a behaviour
  named in config. See `design.md`.
- Choosing by price, latency or quality. The order in the route is the only
  preference.
- Fallback after a provider accepted a job and failed it. The filter decides before
  a request is sent.
- A cross-border register or any country list. Those are the product's data, read
  by the product's filter.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `model-access`: adds `model-access/FR-057` (a filter chooses among a modality's
  providers) and `model-access/FR-058` (a provider receives no tenant identity, and
  operators hear what was left out). Modifies `model-access/FR-046`, whose route now
  comes from the release's configuration as an ordered list.

## Consumers

one (incubating)

Principle XIII.1 would keep this in the product until a second consumer. It cannot
stay there, because the choice of provider happens inside the gateway, before any
callback the product holds today.

Cost: one behaviour with one callback, one list form for a route, one opaque key for provider input URLs.
Escape hatch: a release names no filter and keeps one binding per modality, and the gateway behaves as it does today, or it calls a provider module directly and takes on what the gateway gives.

## Impact

- `Lagrange.ModelAccess.Media`: `routed/1`, `route/1`, `availability/1`, `tools/0`
  and `providers/0`.
- `Lagrange.ModelAccess.ProviderInputs`, for input URLs.
- `Lagrange.ModelAccess.Config`: the `filter` key, read in the Config module only.
- A new telemetry event for a left-out provider.
- No migration and no Ash resource.
