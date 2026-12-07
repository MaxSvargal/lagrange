## 1. Use by call

- [x] 1.1 Write `platform/FR-362/S1` and `S2` first in `packages/lagrange_kernel/test/lagrange/integrations/use_test.exs`, then add `use: :call` to directions, make `deliver/2` optional, declare `:payments` and `:sign_in`, and add `Lagrange.Integrations.use/3` (design D1). {tokens: 50000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/integrations/use_test.exs` green (S1, S2).
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations.ex -- `use/3` reads the first active connection of any organization
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/use_test.exs -- "platform/FR-362/S1: a payment starts with the organization's own keys"
- [x] 1.2 Let each `LagrangePayments.Provider` take its credentials from a context's options, keeping the release environment as the default for the platform's own billing. {tokens: 40000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/integrations/use_test.exs` green (S1 with the Stripe adapter's own key); the kernel adapter passes `provider.config(credentials)` as explicit options through `PaymentProviders.Provider.apply_with/4`, and a call for an account never reads the release's credentials (`packages/payment_providers/test/credentials_test.exs`).
  Fault-injection: packages/payment_providers/lib/payment_providers/providers/stripe.ex -- the context's key ignored for the release's key
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/use_test.exs -- "platform/FR-362/S1: a payment starts with the organization's own keys"

## 2. Needs

- [x] 2.1 Write `platform/FR-363/S1` to `S3` first in `packages/lagrange_kernel/test/lagrange/integrations/missing_test.exs`, then add the optional `features/0` callback and `Lagrange.Integrations.missing/2` (design D2). {tokens: 30000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/integrations/missing_test.exs` green (S1 to S3). `features/0` and `currencies/0` landed with 1.1's `Provider` callbacks.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations.ex -- currencies not compared
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/missing_test.exs -- "platform/FR-363/S1: rubles need a ruble provider"

## 3. Callbacks

- [x] 3.1 Write `platform/FR-364/S1` and `S2` first in `packages/lagrange_kernel/test/lagrange/integrations/callback_test.exs`, then route callbacks by connection id and fetch through the same connection (design D3). {tokens: 40000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/integrations/callback_test.exs` green (S1, S2, the plug's routing). A paused connection answers 503 so the provider resends; an unknown connection answers 404. The product plugs `Lagrange.Integrations.Callback` in after its plug that assigns `tenant_id`: the web kit has no host-to-tenant plug to put it behind.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations/callback.ex -- the callback body's status taken without the fetch
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/callback_test.exs -- "platform/FR-364/S1: a forged paid callback changes nothing"
