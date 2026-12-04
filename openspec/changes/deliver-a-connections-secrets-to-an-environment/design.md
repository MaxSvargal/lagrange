## Context

Two stores of secrets exist: the organization's connections (kernel)
and the project's typed application secrets (hosting). Only the second
reaches an application. `ApplicationEnv` already orders settings,
secrets and the AI token, and already refuses a live platform default.

Reuse record: `ApplicationEnv`'s file, order and live refusal; the
kernel's `Provider` behaviour and `Connection` encryption; the payments
package's fake provider. New: two optional callbacks, one attribute.

## Decisions

### D1 The provider names its variables

`env(credentials_and_settings) :: [{name, value}]`, optional. The
platform does not invent names; each provider uses the names its own
SDK documents. Alternative: a generic `<PROVIDER>_<FIELD>` scheme
(rejected: an application would need platform-specific code to read
them).

### D2 Order

Settings, then connection variables, then typed secrets, then the AI
token. A typed secret wins over a connection's, so an owner can override
one key for one project.

### D3 Test set beside live set

`test_credentials` is a second encrypted map on `Connection`, optional.
The environment's kind picks the set: `sandbox` takes test, others
live. `live?/1` on the provider (for Stripe, a `sk_live_` or `rk_live_`
prefix) is the last check before the file is written; a sandbox value
it recognises is dropped and logged by name. Alternative: one map and
a `mode` flag (rejected: switching would erase the other set).

### D4 Fake provider for no test mode

`test_mode?/0` false and no test set: a sandbox gets the fake
provider's `env/1` (a local URL and a placeholder key) so the
application's code paths run and nothing leaves.

## Risks

- An owner who never enters test keys gets the fake provider in
  sandboxes even where a test mode exists. Studio can prompt for them;
  the fake is still safe.

## Open questions

1. **When a provider has a test mode and the owner entered no test
   keys, what does a sandbox get?** Options: (a) the fake provider;
   (b) nothing, and the application fails at boot. Recommendation: (a).
   The person's app keeps working while they build, and no live key is
   exposed.
