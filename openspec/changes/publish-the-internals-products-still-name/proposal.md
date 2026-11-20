## Why

Reelsberry's `mix precommit` fails its tier gate (`testing/FR-293`) with a ceiling of 0. Twelve references to nine untagged framework modules remain after every reference with a public replacement was moved to it (branch `claude/fix-precommit-gates-65e355`, 2026-11-18). The graph gate adds four surface findings for the same names. The product may not raise its ceiling, so each module needs a public or extension entry point here. For example `Lagrange.Engine.Flow.Info` (`engine/flow/info.ex:1-2`) carries no tier tag, so the gate counts it as internal.

`name-public-replacements-for-the-internals-products-use` already covers two of the nine: `Lagrange.Product.Info` (the unfiltered channel list) and `Lagrange.Platform.Release.Template.files/0`. This change covers the other seven:

| Module | Reelsberry call site | Job the product needs |
|---|---|---|
| `Lagrange.Engine.Flow.Info` | `library/picks.ex`, `studio/start.ex`, `test/support/render_fixtures.ex` | read a flow's `form/1`, `steps/1`, `all_steps/1` |
| `Lagrange.Accounts.Notification` | `notifications.ex` | `recipients/3` for a tenant, subject and record |
| `Lagrange.Platform.Config` | `studio/payments.ex` | follow a tenant's billing: subscribe to `Lagrange.Billing.topic/1` on the platform's PubSub |
| `Lagrange.Passkeys` | `controllers/identity_controller.ex` | `relying_party/1` for the WebAuthn options |
| `LagrangeMedia.Cost` | `test/support/fake_media.ex`, `recording_provider.ex` | build the `Cost` a `LagrangeMedia.Provider` callback returns |
| `Lagrange.Platform.Serving` | `test/reelsberry/media/deploy_test.exs` | `reset/0` after a test that serves a model |
| `LagrangeGen.Encapsulated.Check` | `.gatehouse.exs` | the `encapsulated libraries` gate step the installer writes |

Setting `config :lagrange_kernel, Lagrange.Platform, pubsub:` in the product is not an option: it puts the product over its connection ceiling (`platform/FR-089`).

## What Changes

- **Spark info is public.** `Lagrange.Engine.Flow.Info` is tagged `:public`. The `Lagrange.Engine.Flow` extension already points readers to it.
- **Recipients are public.** `Lagrange.Accounts.Notification.recipients/3` is reachable from a `:public` module. Either the module is tagged, or the function moves to the public notification facade with a `facade:` pointer.
- **Billing has a subscribe.** `Lagrange.Billing.subscribe/1` subscribes the caller to `topic/1` on the platform's PubSub. A product then never names `Lagrange.Platform.Config`.
- **The relying party is public.** `Lagrange.Passkeys` is tagged `:public`, or `relying_party/1` is exposed by the public passkey surface.
- **Cost is an extension type.** `LagrangeMedia.Cost` is tagged `:extension`, since `LagrangeMedia.Provider` callbacks return it.
- **Serving resets through the test kit.** `Lagrange.Platform.Test` (already `:public`) gains `reset_serving/0`, delegating to `Lagrange.Platform.Serving.reset/0`.
- **The gate step is an extension.** `LagrangeGen.Encapsulated.Check` is tagged `:extension`, because the installer and `priv/base/.gatehouse.exs` tell every product to name it.
- Each new tag or function gets its `api.snapshot` row and one changelog entry per package. Nothing is removed, so the change is not breaking.

## Non-Goals

- Changing what any of the seven does.
- The two modules owned by `name-public-replacements-for-the-internals-products-use`.
- Product ceilings. Reelsberry keeps its 0.

## Impact

- `lagrange_engine`, `lagrange_kernel`, `lagrange_billing`, `lagrange_model_access` and `lagrange_gen`: tags, two new functions, and `api.snapshot` rows.
- Capability: `platform`.

## Consumers

- Reelsberry, branch `claude/fix-precommit-gates-65e355`. Its changes are staged and waiting for this change and its dependency to land. It then moves its pin, renames `Config.pubsub()` to `Billing.subscribe/1` and `Serving.reset/0` to `Platform.Test.reset_serving/0`, and commits with a green precommit.
  Cost: two call-site edits. The tag-only modules need none.
  Escape hatch: none needed. Nothing is removed.
- Axonn: any reference to these modules stops counting against its ceiling.
