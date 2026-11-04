## Why

Sign-in is the platform's: one set of rules for every product. A person
signs in with a password, a passkey or a magic link, a session lives as
long as the platform says, and a password is judged only for its length
(`accounts/FR-033`). An operator can lock one user (`accounts/FR-022`),
attempts are held back (`accounts/FR-049`), and
`Lagrange.Accounts.Telemetry` reports sessions and bindings.

An accounting product (RESHER, change 151, decision D11) needs rules per
organization that the platform cannot express today:

- a password policy the owner sets for the company, and a forced change
  when a password no longer meets it;
- a sign-in journal the company can read;
- a session that ends after a period without activity;
- closing an organization to sign-in for maintenance, with operators
  still let in.

A product can build these screens itself, but every platform path that
reaches a session around them defeats them: a passkey or a magic link
skips the password policy and the forced change, and self-registration
skips invitation-only admission. Those paths must be switchable off by
the product. The rule this protects is the one the platform may refuse
for: a hole in access.

## What Changes

- **A `sign_in` section in the product declaration.** It lists the
  sign-in methods the product offers (`:password`, `:passkey`,
  `:magic_link`) and whether anyone may register. A method not listed is
  off on every surface: its routes answer as for an unknown path, and its
  actions refuse.
- **Sign-in rules on the product's authority.** The authority of
  `admit-a-product-with-its-own-access-model` gains optional callbacks.
  The platform asks it at each binding to an organization whether to admit,
  to require a password change first, or to refuse with the product's
  message; it asks it to judge a new password for each organization the
  person belongs to; and it asks it for the organization's idle limit.
- **An idle limit.** A session bound to an organization with an idle
  limit ends when no request from the person arrives for that long. The
  next request goes to sign-in and comes back to where the person was.
- **A journal feed.** The platform's binding telemetry tells of each
  binding, each refused binding and each ended binding, with the
  organization, the person and the reason; a binding that ends gains an
  event with its reason. The product writes its own journal rows from a
  handler.
- **Three account rules stated.** A refused sign-in gives one answer
  whether or not the account exists (kept as it is, now promised). A
  password change ends the person's other sessions and keeps the one
  that changed it. An organization's bound sessions are listed to it and
  ended one at a time, and an ended session closes its live pages.

## Non-Goals

- A platform password-policy editor, journal page or maintenance switch.
  The product draws them over its own data.
- Per-organization sign-in methods. Methods are per product.
- Attributing a failed password attempt to an organization. Before a
  binding the platform does not know which organization was meant, and
  naming one would say the account exists (see design, Open Questions).
- Changing `accounts/FR-049` throttling or `accounts/FR-022` locks.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `accounts`: adds `accounts/FR-059` (a product lists its sign-in
  methods), `accounts/FR-060` (a binding asks the product's
  authority), `accounts/FR-061` (a new password is judged by the product for
  each organization), `accounts/FR-062` (an idle session ends) and
  `accounts/FR-063` (each binding and its end is told through telemetry),
  `accounts/FR-064` (a refused sign-in hides whether the account exists),
  `accounts/FR-065` (a password change keeps the session that made it)
  and `accounts/FR-066` (an organization's sessions are listed and ended).

## Impact

`lagrange_kernel` accounts gain three optional authority callbacks, one
declaration section, checks in `Lagrange.Accounts.Binding.bind/2` and in
the password actions, and one telemetry event. `lagrange_web_kit` gains an idle check in the
session plug and LiveView mount, and drops the routes of unlisted
methods. A product that declares no `sign_in` section sees no change: all
three methods stay on, registration stays open, and no sign-in rule is
asked.

## Consumers

one (incubating)

RESHER is the only product with per-organization sign-in rules today.
The app builder declares no `sign_in` section.

Cost: one declaration section, three optional callbacks on the existing authority, one telemetry event, one plug check.
Escape hatch: declare no `sign_in` section, and sign-in behaves as today.
