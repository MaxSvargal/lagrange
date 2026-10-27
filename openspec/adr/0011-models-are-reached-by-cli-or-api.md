# ADR 0011: a model is reached through the agent CLI or through a provider's API

- **Status:** accepted
- **Date:** 2026-10-18
- **Produced by:** `reach-models-over-api`
- **Applies to:** `packages/lagrange_model_access`, `Axonn.Hosting.AiGateway`,
  every caller of `Lagrange.ModelAccess.Backend`
- **Supersedes:** D106 (2026-08-23), "calling an LLM over an HTTP API is
  banned". D106's text is in git history with the Spec Kit corpus; this
  record is where its status is read.
- **Amends:** ADR 0004's Consequences ("The HTTP-API ban stands") and the
  premise of its rejected alternative D1.

## Context

D106 left one agent backend kind, `:delegated_cli`, and declared four
guarantees below `:provided` with no way back: `per_call_tracing`,
`consumption_measurement`, `cost_basis` and `prompt_version`. The ban was
not the whole truth. `Axonn.Hosting.AiGateway` called the Messages API for
generated apps and recorded `backend_kind: :direct_api`, a kind
`Backend.kinds/0` denied. `Lagrange.ModelAccess.Images` called Gemini over
HTTP, and `model-access/FR-036` argued that this was a platform tool rather
than a backend. Three ways out to a provider sat under three vocabularies.

The owner withdrew the ban on 2026-10-18.

## Decision

**A model is reached through the local agent CLI or through a provider's
API, chosen per tier binding.**

1. `Backend.kinds/0` is `[:delegated_cli, :api]`. In `:delegated_cli` the
   harness runs the tool loop. In `:api` the platform runs it over the
   provider's messages API, with the same tools, and observes every model
   call. Both implement `Lagrange.Engine.Harness`, so the engine cannot tell
   which kind ran.
2. **The credential decides what the CLI may hold.** The delegated CLI runs
   only on the platform's OAuth token. An API key, the platform's or an
   organization's, goes to the provider's API through `:api` and never into
   a child process's environment.
3. **Every way out is one row in one guarantee table.** Agent kinds, image
   generation and the application gateway share `Availability`, `Refusal`,
   one consumption shape and one table. Each row states where its loop runs:

   | `loop` | Meaning |
   |---|---|
   | `:harness` | the harness runs the loop; the platform sees its report |
   | `:platform` | the platform runs the loop and sees each call |
   | `:none` | a single generation call, with no loop and no tools |

   The difference between the kinds is a property of a row, not an argument
   about a ban. `FR-036` states the property.
4. `:api` declares the four guarantees D106 demoted as `:provided`. The
   levels D106 left on `:delegated_cli` stay where they are, because that
   kind still runs an opaque loop.

## Consequences

- ADR 0004's D1 rejected a behaviour because it would have had one
  implementor while the ban held. There are now two implementations of the
  harness port, so that premise is gone. `Cli.Driver` stays the CLI's own
  seam; the platform's loop is a second driver behind it.
- Cost can move from a subscription to metered API use. The kind is bound
  per tier, defaults to `:delegated_cli`, and plan caps and run budgets hold
  either kind.
- The platform now runs file and shell tools itself. Every such call goes
  through `ExSandbox` with the run's grants; there is no unconfined path.
- Rollback is binding every tier to `:delegated_cli`.
