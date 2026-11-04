## Why

Model access has no notion of where data may go.

- The catalog knows three providers, `:anthropic`, `:bedrock` and
  `:vertex`, all serving Claude models (`Lagrange.ModelAccess.Catalog`,
  `@providers`). Bedrock and Vertex take a region from the environment
  (`Lagrange.ModelAccess.Providers`), one per deployment, not per tenant.
- A tier's binding to a model and a provider is "the same for every
  tenant" (`Lagrange.ModelAccess.Tier` moduledoc).
- `Lagrange.ModelAccess.Api.Provider` has one implementation, Anthropic's,
  and an organization's own key is accepted for that provider only
  (`Lagrange.ModelAccess.Api.TenantKey`, `@provider "anthropic"`).
- Nothing records which kinds of data a prompt carries, so nothing can
  refuse to send them.

An accounting product for Russian companies (RESHER) works under 152-FZ:
personal data of Russian citizens is recorded and stored in databases in
Russia, and transfer abroad is restricted. Counterparty contacts,
employees and customers of a shop are personal data. A prompt that carries
them to a provider outside Russia is a transfer the company may not be
allowed to make. Under the user rule this is a harm worth refusing: the
company, not the platform, carries the fine.

## What Changes

- **Jurisdiction on a binding.** Each provider binding declares the
  jurisdiction its calls are processed in. A deployment's Bedrock or Vertex
  region maps to one.
- **Residency on a deployment.** A deployment declares, per data class,
  the jurisdictions its data may be sent to. With no declaration nothing
  changes. Per-tenant residency waits until two tenants of one product
  differ.
- **Data classes on prompts.** An attribute a product marks `sensitive?`
  is `:personal`. A model step declares the classes it `sends`. A prompt variable bound to a classified attribute
  renders only for a step that lists its class.
- **Fail closed.** Resolution keeps only bindings whose jurisdiction the
  residency allows for every class the step sends. With none left,
  the step fails before any call with `:no_resident_provider`, and no
  request leaves.
- **An in-region adapter.** A second `Api.Provider` implementation speaks
  an OpenAI-compatible chat API, so an in-region or self-hosted model can
  be bound. Its row in the guarantee table states what it provides, its
  model is marked as not supporting tool use, and a step that calls tools
  cannot bind it.
- **The code stays generic.** 152-FZ is the first residency a product
  declares; the platform names no law.

## Non-Goals

- Choosing or contracting a specific Russian model provider.
- Legal advice on when a transfer is allowed. The deployment declares its
  residency; the platform enforces it.
- Data residency for the database, backups or logs. Hosting already
  decides where those live; this change is about model calls.
- Changing the delegated CLI kind. It stays on the platform's providers
  and binds only where residency allows.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `model-access`: adds `model-access/FR-063` (jurisdiction on a binding
  and residency on a deployment), `model-access/FR-064` (a step sends only the
  classes the residency allows, or fails before the call) and
  `model-access/FR-065` (an in-region adapter with its guarantee row).

## Impact

Model access gains a jurisdiction on bindings, a residency in the
deployment's configuration, a filter in resolution, and one adapter. The
engine's model step gains `sends`, and prompt rendering checks variable
classes. A deployment with no residency resolves as today. No migration.

## Consumers

one (incubating)

RESHER is the first product whose deployment declares residency. A second
product with personal data under a localisation law moves it to approved.
