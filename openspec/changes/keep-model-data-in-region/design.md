## Context

See proposal.md, Why. Facts that shape the design:

- ADR 0011: a model is reached through `:delegated_cli` or `:api`, and
  every way out is one row in one guarantee table.
- ADR 0007, decision 1: hard ceilings and the credential and tenancy
  boundaries stay in code; settings are rows over code defaults.
- Tier bindings are operator rows, the same for every tenant. Region comes
  from the deployment's environment.
- Prompt templates are Liquid with the variables a pass exposes; the
  variables are known at compile time.

## Goals / Non-Goals

Goals: a tenant's classified data never reaches a provider outside its
residency, and the check happens before any byte leaves. Non-goals beyond
the proposal: no automatic detection of personal data in free text.

## Decisions

### D1. Classify attributes, not prompts

The product marks attributes with a class. A prompt variable's source
attribute gives its class, so the step's `sends` can be checked at render
time without scanning text. Free text a person typed is classed by the
attribute it lives in (a comment field the product marks `:personal`).

Alternatives: detect personal data in the rendered prompt (rejected: a
heuristic either leaks or blocks at random); classify whole resources
(rejected: an item's name is not personal, its supplier's phone is).

### D2. Filter bindings at resolution, fail closed

Residency is a filter after the existing precedence order and before plan
caps. An empty result is a named failure, never a fallback to the default
binding. A step that sends nothing classified is unaffected.

Alternatives: a per-tenant tier binding table (rejected: duplicates the
operator tier rows per tenant); proxying all calls through an in-region
gateway (rejected: moves the problem, the gateway still forwards).

### D3. One generic adapter

An OpenAI-compatible chat API covers self-hosted servers (vLLM and
similar) and most in-region vendors. One `Api.Provider` module, configured
per binding, with an honest guarantee row. A vendor that needs more gets
its own module later.

Alternatives: one module per vendor now (rejected: no second consumer);
the delegated CLI with a custom endpoint (rejected: ADR 0011 keeps API keys
out of child processes, and the CLI's loop is opaque).

## Reuse record

- `Lagrange.ModelAccess.Api.Provider` behaviour: reused; a second
  implementation.
- The guarantee table (ADR 0011): reused; one row.
- Resolution order and plan caps (ADR 0007): reused; one filter step.
- `Lagrange.Metering` consumption shape: reused unchanged.
- Hosting's region decisions: not a candidate; they place storage, not
  model calls.

Enforcement: the boot check rejects unmapped regions; the resolver returns
`:no_resident_provider`; the renderer fails on an undeclared class; tests
for each scenario.

## Risks / Trade-offs

- An in-region model may be weaker. The person sees a slower or plainer
  answer, not a leak; the product can turn the feature off for that tenant.
- A product that forgets to classify an attribute leaks through it. The
  conformance kit for model steps lists unclassified attributes a prompt
  reads, so the gap is visible in review.

## Open Questions

- Which jurisdictions does the first version name, and who maintains the
  region map?
- Should a tenant with residency be refused the delegated CLI kind
  entirely, or only for steps that send classified data?
