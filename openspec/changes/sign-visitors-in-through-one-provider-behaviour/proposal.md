## Why

Products on the platform give their tenants' visitors accounts: Axonn's
sites sign members in (`sign-visitors-in-on-sites`), and a tenant's own
product will want the same. Each would write the same parts: a single-use
link by mail, a session bound to one host, account linking, and later
sign-in with Google or Telegram, each with its own checks (PKCE, nonce,
signed tokens, a bot's hash). The platform's own accounts sign people in
by password only (`packages/lagrange_kernel/lib/lagrange/accounts/sign_in.ex:9`,
`packages/lagrange_gen/priv/templates/accounts/user.ex`). Axonn's draft kept the mechanism in Axonn
until a second product appears. The owner decided on 2026-12-07 that a
clearly generic part goes to the platform at its first use, and that the
platform must already carry the base for Google, Telegram and similar
providers even if they ship in a second version.

## What Changes

- **An open package, working name `visitor_sign_in`**, with no Lagrange
  dependency, so a generated application signs its visitors in with the
  same code (Principle XIII rule 9).
- **One provider behaviour.** `start(params, ctx)` answers a redirect or
  a sent mail, `finish(params, ctx)` answers a verified identity
  `{provider, subject, email, email_verified?, name}`. A contract suite
  any provider passes: a replayed, expired or altered answer is refused.
- **Mail link, first version.** A single-use link valid for 15 minutes
  that opens a confirmation page and signs in only on its button, at
  most 3 mails per address per 15 minutes, answered alike whether the
  address is known.
- **Google and Telegram, second version, on the same behaviour.** Google
  through OpenID Connect with PKCE, state and nonce, keys from Google's
  JWKS; Telegram by its login widget's hash, checked against the bot's
  token and fresh within a day. Both take their credentials from a
  `:sign_in` connection (`offer-payments-and-sign-in-as-connections`).
- **Linking by verified email only.** An identity joins an existing
  account only when both emails are verified and equal; otherwise it is
  a new account the visitor may link while signed in.
- **Sessions per host.** A session cookie bound to one host, signed with
  a key derived from the host's secret, sliding 60 days; ending a
  visitor's sessions is one call.
- **Lagrange's accounts are its second consumer.** The platform's own
  sign-in takes Telegram through the package's provider beside its
  AshAuthentication strategies.

## Non-Goals

- Passwords and passkeys for visitors.
- Roles, spaces, owned records and member pages: the products' (Axonn's
  `sign-visitors-in-on-sites`).
- A platform-run OAuth broker that lets every managed host share one
  Google client. It is a later change once the second version is in use;
  a tenant's own client through its connection works without it.
- Apple, VK, Yandex: each is a provider behind the same behaviour when a
  logged request shows it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `accounts`: visitor sign-in providers, the mail link, Google and
  Telegram, linking, per-host sessions, and Telegram on the platform's
  own sign-in.

## Impact

- A new open package `visitor_sign_in` in `packages/visitor_sign_in`, MIT, with
  the provider contract suite.
- `packages/lagrange_kernel`: the `:sign_in` direction's providers read
  credentials from connections.
- `packages/lagrange_kernel/lib/lagrange/accounts/sign_in.ex`: Telegram
  beside the existing strategies.
- Axonn: `sign-visitors-in-on-sites` builds on it.

## Consumers

- Axonn: `openspec/changes/sign-visitors-in-on-sites/proposal.md` (site
  members by mail link, Google and Telegram in its second version).
- Lagrange accounts: `packages/lagrange_kernel/lib/lagrange/accounts/sign_in.ex`,
  for Telegram on the platform's own sign-in.

Generic: a school's student portal or a clinic's patient cabinet signs
people in through the same providers unchanged; the package names no
product concept, and each product's policy (who may sign in, what a
member sees) stays in the product.
Cost: one open package (a behaviour, three providers, a session plug, a
contract suite) and a `:sign_in` direction in the kernel.
Escape hatch: a product uses AshAuthentication or `phx.gen.auth`
directly, or implements the behaviour for its own provider.
