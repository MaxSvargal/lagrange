## Why

RESHER is replacing its own account rules with the platform's, and for each one it drops it needs the platform's test that proves the rule, found by its requirement key. RESHER's mapping of 2026-11-06 found rules the platform states and tests without a key, rules it tests with no requirement at all, and one rule it cannot meet.

- **Stated, not keyed.** `accounts/FR-047`, `FR-049`, `FR-050`, `FR-052` and `FR-053` have no test carrying their scenario keys anywhere in the repository. Some behaviour is tested under a subject tag only (the withdrawal broadcast), and some is not tested at all (the throttle's limits, a reconnect after a withdrawal).
- **Tested, not stated.** Accepting an invitation with an existing account grants a membership and creates no second account (`invitation_test.exs`, subject tag only). A reset request answers a registered and an unknown address alike and mails only the registered one (`password_reset_test.exs`, guarded as `BUG-038`); `accounts/FR-036` states the same answer only while the mail provider is limited. A reset link works once and expires. Invitation mail escapes the inviter's and the organization's names. A product relying on any of these has no requirement to point at, and a change that breaks one fails no keyed scenario.
- **Not configurable.** The per-address sign-in limit is fixed at 50 an hour (`accounts/FR-049`). RESHER's own rule is 5 in 15 minutes per address, and the platform gives a product no way to declare it.

## What Changes

- **Key the stated rules.** Write the tests for `accounts/FR-047/S1`, `FR-049/S1` to `S4`, `FR-050/S1` and `S2`, `FR-052/S1` and `S2`, and `FR-053/S1` to `S4`, keying an existing test where one already proves the scenario.
- **State the tested rules.** Four requirements, each keyed to the test that proves it: an existing account gains a membership and a current member is not invited again (`accounts/FR-078`); a reset request mails only an existing account and answers alike (`accounts/FR-079`); a reset link works once and expires (`accounts/FR-080`); invitation mail escapes names (`accounts/FR-081`).
- **Let a product set the per-address sign-in limit.** The product declaration's `sign_in` section takes an optional per-address limit that replaces the platform's 50 an hour for sign-in. The other limits, the remembered browser and the hour's ceiling stay (`accounts/FR-082`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `accounts`: four requirements state rules already tested (`accounts/FR-078` to `FR-081`); a product declares the per-address sign-in limit (`accounts/FR-082`).

## Impact

- `lagrange_kernel`: tests and scenario keys; the `sign_in` section of the product declaration gains one option.
- `lagrange_web_kit`: tests and scenario keys; `LagrangeWeb.Auth.Throttle` reads the declared limit.
- Products: none must change. A product that declares no limit keeps `accounts/FR-049`'s table.

## Non-Goals

- Changing any stated rule's behaviour except the per-address sign-in limit.
- Making the reset link's lifetime a product setting. RESHER asks for an hour; the platform's three days stay here, and a separate change decides it.
- Letting a product set the per-client, per-pair, reset or registration limits.
- Raising the hour's ceiling on a hold.

## Assumptions

- A test that already proves a scenario is keyed rather than rewritten; a test is written only where none proves it.
- The reset link's lifetime today is AshAuthentication's default of three days, since `Lagrange.Accounts.User`'s `resettable` block sets none; `accounts/FR-080` states the behaviour as it is.
- RESHER's limit of 5 in 15 minutes is within the hour's ceiling and keeps the remembered browser's exemption, so an owner is not locked out by strangers.

## Consumers

one (incubating)

RESHER is the only product that declares a per-address limit or points its own requirements at these keys today. Axonn and Reelsberry declare no limit and keep `accounts/FR-049`'s table.

Cost: one declaration option and one throttle lookup; the rest is tests and keys.
Escape hatch: declare no limit, and the platform's table applies.
