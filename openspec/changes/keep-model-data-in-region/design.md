## Context

See proposal.md, Why. Facts that shape the design:

- ADR 0011: a model is reached through `:delegated_cli` or `:api`, and
  every way out is one row in one guarantee table
  (`Lagrange.ModelAccess.Backend`).
- ADR 0007, decision 1: hard ceilings and the credential and tenancy
  boundaries stay in code; settings are rows over code defaults.
- Tier bindings are operator rows, the same for every tenant
  (`Lagrange.ModelAccess.Tier`, `tenant_isolation isolated?(false)`). Region
  comes from the deployment's environment (`Lagrange.ModelAccess.Providers`
  reads `AWS_REGION` and `CLOUD_ML_REGION`).
- Prompt templates are Liquid (`Lagrange.Engine.Prompt.Template`), with
  the variables a role call declares by name
  (`use Lagrange.Engine.Roles.Method, variables: [plan: [:objective]]`).

Grounding against the code corrected the first draft in five places:

- **Variables are names, not attribute bindings.** A role call's
  `variables:` lists names under a root; nothing ties a name to the
  attribute it came from, so there is no source class to read today. D1
  adds that tie.
- **No binding carries a jurisdiction, and the Tier row should not.**
  `Tier` holds a model, a provider (`:anthropic`, `:bedrock`, `:vertex`) and
  a backend kind. Where its calls are processed follows from the provider
  and the deployment's region, not from the operator's row, so D2 derives
  it.
- **The residency filter runs last, not before plan caps.**
  `Lagrange.Engine.Profiles.resolve/2` applies layers, then picks a ladder
  rung, then clamps the tier to the plan cap. A filter before the clamp
  would check a tier that the clamp can then replace with one it never
  checked. The filter is the last step, over the tier the clamp left.
- **The guarantee table has no tool use guarantee.** Its guarantees are
  run ownership, per-call tracing, consumption measurement, cost basis,
  model identity, prompt version, cancellation and cost cap; tool support
  is a per-model `tools?` flag in `Lagrange.ModelAccess.Catalog`.
  `model-access/FR-065/S2` needs a guarantee a row can lack, so D3 adds
  `tool_use`.
- **The `:api` kind has one provider for the whole deployment.**
  `Lagrange.ModelAccess.Api` reads its `Api.Provider` module from config,
  defaulting to Anthropic, and builds an Anthropic body. An in-region
  adapter beside Anthropic needs the module per binding, so D3 dispatches
  on the resolved binding.

The engine does not depend on `lagrange_model_access`; it reaches it
through the `Lagrange.Engine.Models` port. The resolver stays pure and
gets what it filters on through that port.

## Goals / Non-Goals

Goals: a tenant's classified data never reaches a provider outside its
residency, and the check happens before any byte leaves. Non-goals beyond
the proposal: no automatic detection of personal data in free text, and
no tier row bound to the adapter.

## Decisions

### D1. Classify attributes, not prompts

The product marks an attribute `sensitive?: true`, Ash's own flag
(`Ash.Resource.Attribute`), and such an attribute is of class `:personal`,
the one class any scenario uses. A role call's variable may name its
source as a resource or as `{Resource, :attribute}` beside its name; its
class is that attribute's class, and a path into a resource variable
(`counterparty.phone`) takes the class of the attribute it reaches. A role call gains
`sends:`, a list of classes, default `[]`. Rendering a variable whose
class the call's `sends` does not list fails before Liquid runs, naming
the variable and the class (`model-access/FR-064/S3`). A variable with no
source has no class. Free text a person typed is classed by the attribute
it lives in (a comment field the product marks `:personal`).

Alternatives: a `data_classes` section of the `Lagrange.Resource`
extension (deferred, see Deferred); detect personal data in the rendered prompt (rejected: a
heuristic either leaks or blocks at random); classify whole resources
(rejected: an item's name is not personal, its supplier's phone is); a
class on the variable itself (rejected: two roles reading the same
attribute could disagree).

### D2. Jurisdiction is derived; filter bindings last, fail closed

A binding's jurisdiction follows from its provider. `:anthropic` is `:us`
in code. `:bedrock` and `:vertex` map their region through a region map in
`Lagrange.ModelAccess.Providers`; the model access extension's boot check
fails on a configured region the map lacks, naming it
(`model-access/FR-063`). The adapter binding reads its jurisdiction from
the environment with its base URL, key and model, and a value outside the
known jurisdictions fails the same check. The first version names `:us`,
`:eu` and `:ru`; the region map is code, maintained by whoever adds a
region, under the same review as any code (resolves the first open
question).

The map lists only regions inside a jurisdiction: AWS and Google Cloud
regions in the United States are `:us`, those in an EU member state are
`:eu`. London and Zurich are left out on purpose: they are outside the
EU, and a deployment there stops at boot until someone names their
jurisdiction. Vertex's `global` endpoint is `:global`, which a residency
allows only by naming it. A region is checked only when its variable is
set, so a deployment that binds neither Bedrock nor Vertex boots as
before. The boot check is `region_map` on the model access extension.

The deployment's residency is configuration,
`config :lagrange_model_access, :residency, personal: [:ru]`, read in
`Lagrange.ModelAccess.Config`: per data class, the jurisdictions that
class may go to. A deployment with none resolves exactly as before.

The `Lagrange.Engine.Models` port gains two callbacks: the candidate
bindings for a tier, each with its jurisdiction and the guarantees its row
provides, and the deployment's residency. `Profiles.Loader.context/2` reads both
into the `%Context{}`. The candidates, in order, are the tier's own
binding, the same model on each other configured catalog provider, then
the configured adapter binding. After the plan cap clamp, `resolve/2`
keeps the first candidate whose jurisdiction the residency allows for
every class the step sends and whose row provides every guarantee the
step needs (a model that supports tool use, for a step that calls
tools). None left is
`{:error, :no_resident_provider}` naming the classes, the allowed
jurisdictions and any missing guarantee, raised before the backend starts.
It is never a fallback to the default binding. A step that sends nothing
classified is unaffected.

The delegated CLI is refused only for a step that sends classified data,
and only because its binding's jurisdiction is outside the residency; no
separate rule names the kind (resolves the second open question).

Alternatives: a per-tenant tier binding table (rejected: duplicates the
operator tier rows per tenant); proxying all calls through an in-region
gateway (rejected: moves the problem, the gateway still forwards); a
jurisdiction column on `Tier` (rejected: an operator could write `:ru` on
a Bedrock row in `us-east-1`).

### D3. One generic adapter, a model without tool use

An OpenAI-compatible chat API covers self-hosted servers (vLLM and
similar) and most in-region vendors. One `Api.Provider` module translates
the Anthropic-shaped body to chat completions and maps the reply's usage to
`input_tokens` and `output_tokens`, so consumption is recorded in the
existing shape (`model-access/FR-065/S1`). Only the `:api` kind reaches
it. `Lagrange.ModelAccess.Api` picks the provider module from the resolved
binding: the adapter's for the adapter binding, the configured one
otherwise.

The adapter gets its own row in the guarantee table,
`:openai_compatible`, stating each existing guarantee. Its catalog model
is marked `tools?: false` (`Lagrange.ModelAccess.Catalog`), the per-model
flag tool support already lives in: tool calls over chat completions
differ by server, and a model that claims them would be a guess. A vendor that needs more gets its own module and
row later.

Built as follows. The adapter's model sits beside the Claude models, not
among them, so no tier binds to it and the shipped-model checks stay about
Claude; only the candidate list offers it. A launch on the adapter reads
`OPENAI_COMPATIBLE_API_KEY` and never falls back to the platform's or a
tenant's Anthropic key, so no Anthropic secret reaches a third-party host.
Its consumption names `openai_compatible` as the backend. The catalog does
not price the adapter's model, so its row declares `cost_basis` and
`cost_cap` as not provided; tokens are still recorded. A step calls tools when its
profile allows built-in or platform tools. Every `:no_resident_provider`
refusal carries `missing`: `[:tool_use]` when a resident candidate existed
but none supports tool use, else `[]`.

Alternatives: one module per vendor now (rejected: no second consumer);
the delegated CLI with a custom endpoint (rejected: ADR 0011 keeps API keys
out of child processes, and the CLI's loop is opaque).

## Reuse record

- `Lagrange.ModelAccess.Api.Provider` behaviour: reused; a second
  implementation.
- The guarantee table (ADR 0011): reused; one row.
- The catalog's `tools?` flag: reused for the adapter's model.
- Ash's `sensitive?` attribute flag: reused as the `:personal` class.
- `Lagrange.ModelAccess.Config`: reused; the residency is one key.
- Resolution order and plan caps (ADR 0007): reused; one filter step after
  the clamp.
- `Lagrange.Engine.Models` port: reused; two callbacks.
- `Lagrange.Extension` boot checks: reused for the region map.
- `Lagrange.Metering` consumption shape: reused unchanged.
- Hosting's region decisions: not a candidate; they place storage, not
  model calls.

Enforcement: the boot check rejects unmapped regions; the resolver returns
`:no_resident_provider`; the renderer fails on an undeclared class; the
promoted guarantee-ledger test keeps the adapter's row total; tests for
each scenario.

## Risks / Trade-offs

- An in-region model may be weaker. The person sees a slower or plainer
  answer, not a leak; the product can turn the feature off for that tenant.
- A product that forgets to classify an attribute leaks through it. The
  conformance kit for model steps lists unclassified attributes a prompt
  reads, so the gap is visible in review.
- A product step that calls tools has no in-region binding until an
  adapter model supports tool use. It fails closed with the missing tool
  use named, which is the intended trade.

## Deferred

Cut by the owner's simplification review; each returns when its trigger
holds.

- **Per-tenant residency rows** (`Lagrange.ModelAccess.Residency`, its
  policies and migration). Residency is declared once per deployment until
  two tenants of one product need different ones.
- **A `data_classes` section and verifier** on `Lagrange.Resource`. Ash's
  `sensitive?` is the `:personal` class until a scenario needs a second
  class, such as `:financial`.
- **A `tool_use` guarantee** across the whole ledger. The catalog's
  `tools?` flag on the adapter's model carries it until a row other than
  the adapter lacks tool use.

## Open Questions

None. Both draft questions are resolved under D2.
