## Context

`Media.request/3` runs `routed`, `offered`, `provider.estimate`, `price`, `presign`,
`reserve`, `submit`, `record`. `routed/1` reads `routes` as `%{modality => binding}`
from config, and returns `{:error, :not_configured}` when a binding is absent or has
no credential. `availability/1`, `tools/0`, `providers/0` and `provider/1` all read
one binding per modality. `model-access/FR-046` says the route comes from "the
tenant's profile", but the code reads config only. This change corrects the sentence.

`presign/2` calls `ProviderInputs.urls/2`, and `Objects.key/1` shapes a key as
`<tenant_id>/assets/<id>`. `LagrangeMedia.Providers.Fake` stores the request it
received under its ref, so a scenario can read exactly what a provider got.

## Goals / Non-Goals

**Goals:** a product can state which provider may take which request, nothing leaves
for a refused provider, the release still starts, and a person gets a sentence.

**Non-Goals:** see `proposal.md`.

## Decisions

- **A behaviour module named in config, not a product DSL entity.** The behaviour is
  `permit?(provider_id, facts) :: boolean` with
  `facts = %{tenant_id, modality, operation, data_class}`, and all but the provider
  are nil at boot. Principle XIII.5 says behaviour is code, and ADR 0012 rule 2 says a
  declaration needs three uses. This has one. Alternative: an entity in
  `Lagrange.Product`. Rejected until a second filter-like use exists. ADR 0010 decision
  3 holds in substance, because the module is the product's and config already names
  the routes beside it.
- **The data class is stated by the caller and is opaque to the platform.** It is an
  option on `Media.request/3`, read only by the filter. No class means nil, and a filter
  that protects a class decides what nil means for it. The platform does not guess
  what is personal.
- **Filter before estimate.** A refused provider must not receive an estimate call,
  which may hit its API. So the choice happens inside `routed/1`, first in the pipeline.
- **Fail closed.** A raising filter refuses, because the failure mode of the other choice
  is data at the wrong provider. The user's experience rule permits a refusal for a
  security hole, and the refusal is a sentence, not a crash.
- **A list is the only new route shape.** `route/1` normalises a binding to a one-element
  list, and every reader folds over the list. `availability/1` and `tools/0` ask the
  filter with nil facts and report the first allowed provider.
- **`provider/1` keeps every listed provider, allowed or not.** A webhook from a job
  already submitted must still resolve after a filter change.
- **Opaque input keys through a copy to an outbound prefix.** Each input is copied to
  `media-outbound/<random>` and presigned there, with the store's lifecycle rule removing
  it within a day. Alternative: a signed route on the platform that streams the bytes.
  Rejected, because it adds an always-reachable public route and pushes large video
  through the node. Alternative: change the asset key shape. Rejected, because `Objects.key/1`
  is shared by removal paths and a migration of stored keys is far more than this needs.
- **Told once per node.** A filter refusing the same provider on every request must not
  flood logs. A persistent-term set of `{provider, modality}` holds what was reported.
- **One assumption.** The list's order is a preference that a product sets per release, not
  per tenant. A tenant-level preference waits for a consumer.

## Reuse record

- `Media.routed/1`, `sentence/1`, `Backend.unavailable/3`: reused for the refusal, so a
  control reads a refused modality as it reads an unconfigured one.
- `LagrangeMedia.Providers.Fake` request store: reused as the oracle for what was sent.
- Boot checks with `{:warn, message}` (`Lagrange.Platform.Application`): reused for the warning.
- `ProviderInputs.urls/2`: reused and narrowed to the copy.
- `Config.of/1`: reused as the only reader of the `filter` key.

## Enforcement

`routed/1` is the only path to a provider module, and it asks the filter. A boundary test
checks that no caller outside `Media` calls a provider's `submit`. Scenarios
`model-access/FR-057/S1-S5`, `FR-058/S1-S3` and `FR-046/S4` are graded by contract tests
over two fake provider ids.

## Risks / Trade-offs

- [The copy adds latency and a store write per input] → A copy on one store is cheap
  against a provider job that takes minutes, and a job with no inputs skips it.
- [A provider's own logs still hold the prompt text] → A prompt can hold a name. The
  platform cannot scrub it, so a product whose filter admits a provider has accepted that
  provider for that class.
- [A filter that reads a database slows each request] → The behaviour's doc says it must
  answer from memory. A product's list is loaded once.
