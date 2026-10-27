# ADR 0010: One platform, many products

- **Status:** accepted
- **Date:** 2026-10-17
- **Produced by:** `refine-the-platform-and-framework`
- **Applies to:** `apps/**`, `packages/**`, `ops/contexts.exs`, every
  product built on the framework
- **Amends:** ADR 0008's layer table. `Hosting`, `Routing` and `Sandbox`
  move from L1 to L3. Everything else in ADR 0008 and ADR 0009 stands.

## Context

ADR 0008 made Axonn the first customer of a generic agent framework. The
second customer is Reelsberry, a video-generation product sold under its
own brand. It needs accounts, billing, metering, storage, notifications
and the engine. It does not host applications, route custom domains or
serve an AI gateway to generated code. Today all three of those are
platform services, platform services name the builder's events, and the
engine speaks the builder's vocabulary.

## Decision

1. **One platform core, shared by every product.** It is upgraded in
   place for all of them. A capability enters the core only when every
   product could use it. Two that qualify now are media storage and a
   second payment provider.
2. **Capabilities one product needs belong to that product.** Application
   hosting (`Hosting`, `Routing`, `Sandbox`, the AI gateway) is the app
   builder's L3 capability. If a second product ever needs it, it moves to
   a package both depend on, not back into the core.
3. **A product extends the platform only through its declaration.** The
   product declares, in one Spark DSL (`use Lagrange.Product`), its identity
   (name, theme, currency, payment provider), notification subjects,
   guidance kinds, meters and inbound webhook sources. A platform service
   never enumerates one product's facts. The declaration is checked when
   the product compiles and read by the platform at run time, so the
   platform never compiles against a product. A stored value no longer
   declared is tolerated. Plans and prices are billing data, not
   declarations.
4. **The framework speaks no product's words.** Seams receive declared
   data. A ceiling counts product words in framework source and only goes
   down.
5. **A product is a release.** The umbrella builds one release per
   product. Each release has the platform, the framework and that product,
   with its own runtime configuration (domains, sender address, legal
   details, credentials) and its own database. Products never name each
   other. There is no separate brand concept: a product's identity is part
   of its declaration. If one product ever ships under several identities,
   the runtime configuration gains a brand key and nothing else changes.

## Consequences

- A product team changes the platform by proposing a new section of the
  product declaration, not by adding an atom to a list.
- Framework features that Reelsberry needs, and that the builder will use
  too, land as framework changes, never as Reelsberry code. Examples:
  gates in flows, rollback with stale steps, variants, per-step cost
  reservation, and a media gateway.
- The app builder pays a one-time move. Nothing changes for its users.
