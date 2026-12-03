## Why

Axonn's `run-simple-projects-on-the-platform` (task 3.9, design D9,
`axonn@cab56c288:openspec/changes/run-simple-projects-on-the-platform/tasks.md:321`)
lets an application with a backend call its providers directly, like
any Phoenix application, with secrets set from the owner's connections.
A sandbox, where an agent writes code, must hold only test-mode
secrets, so code written there never holds a live key; a provider with
no test mode gets the fake provider there.

Today an organization's connections (`Lagrange.Integrations.Connection`)
serve the platform's own deliveries only. An application reads its
secrets from `ApplicationEnv`, which writes project settings and
secrets typed by hand, and already refuses a live value as a platform
default. A connection's credentials never reach an environment, so the
owner types each key twice and a live key can be typed into a sandbox.

## What Changes

- **A connection's secrets become environment variables
  (`sandbox/FR-1572`).** A provider may declare `env/1`, mapping its
  credentials and settings to variable names (for Stripe
  `STRIPE_SECRET_KEY`, `STRIPE_PUBLISHABLE_KEY`). `ApplicationEnv`
  writes, for each default active connection of the project's
  organization, those variables after the project's settings and before
  its typed secrets, so a typed secret still wins.
- **A sandbox gets test mode only (`sandbox/FR-1573`).** A connection
  holds an optional test credential set beside its live one. A sandbox
  environment receives the test set; a staging or production
  environment receives the live set. A sandbox never receives a value
  the provider's `live?/1` recognises, whatever its source, and a
  refusal is logged naming the variable. A provider with no test mode
  gives a sandbox its fake provider's variables.

## Non-Goals

- New providers, or test keys for any provider that has none.
- Changing how the platform's own deliveries pick credentials.
- The studio screen where an owner enters test keys: the product's.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: `sandbox/FR-1572`, `sandbox/FR-1573`.

## Consumers

- Axonn: task 3.9 of `openspec/changes/run-simple-projects-on-the-platform/tasks.md`;
  generated applications read the provider variables; studio asks for
  test keys when the provider has a test mode.
- `lagrange_payments`: its Stripe and YooKassa providers declare `env/1`
  and `live?/1`.

Cost: two optional provider callbacks, one test credential map, one
step in `ApplicationEnv`.
Escape hatch: a provider without `env/1` delivers nothing, as today.

## Impact

- `lagrange_kernel`: `Lagrange.Integrations.Provider` (`env/1`,
  `live?/1`, `test_mode?/0`, all optional), `Connection`
  (`test_credentials`, encrypted like `credentials`).
- `lagrange_hosting`: `ApplicationEnv.deliverables/1`.
- `lagrange_payments`: the providers' callbacks.

## Evidence

Read on Lagrange 46282fbd4c and Axonn `axonn-specs-1203`, 2026-12-03.

| What | Where |
|---|---|
| Task 3.9 and D9 | `axonn@cab56c288:openspec/changes/run-simple-projects-on-the-platform/tasks.md:321`, `axonn@cab56c288:openspec/changes/run-simple-projects-on-the-platform/design.md:376` |
| Environment secrets come from settings, typed secrets and the AI token | `packages/lagrange_hosting/lib/lagrange/hosting/application_env.ex:180` |
| A live value is already refused as a default | `packages/lagrange_hosting/lib/lagrange/hosting/application_env.ex:215` |
| A connection holds one credential map | `packages/lagrange_kernel/lib/lagrange/integrations/connection.ex:147` |
| A Stripe connection records `livemode` | `packages/lagrange_hosting/lib/lagrange/hosting/payment_connection.ex:67` |
