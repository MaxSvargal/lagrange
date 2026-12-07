## Context

The platform's own accounts use AshAuthentication (password, mail
confirmation). Generated tenant applications are plain Phoenix and carry
no Lagrange, so whatever signs their visitors in must run without Ash.
Axonn's `sign-visitors-in-on-sites` planned mail-link sign-in on
`phx.gen.auth`'s magic link and left Google and Telegram out.

## D1. The behaviour

```elixir
@type identity :: %{provider: atom, subject: String.t(), email: String.t() | nil,
                    email_verified?: boolean, name: String.t() | nil}
@callback start(params :: map, ctx :: map) :: {:redirect, url} | {:sent, :mail} | {:error, term}
@callback finish(params :: map, ctx :: map) :: {:ok, identity} | {:error, :expired | :replayed | :invalid}
```

`ctx` carries the host, its secret, the connection's settings and
secrets, the store and the clock. `VisitorSignIn.ProviderCase` is the
contract suite: an answer used twice, past its time, or with one byte
changed is refused.

## D2. Providers

| Provider | Version | Check | Credentials |
|---|---|---|---|
| `MailLink` | 1 | a single-use token stored hashed, 15 minutes, confirmed by a button | none (the host's mail) |
| `Google` | 2 | OIDC code flow, PKCE S256, state and nonce, `id_token` checked against JWKS, `iss`, `aud`, `exp` | client id and secret from a `:sign_in` connection |
| `Telegram` | 2 | HMAC-SHA256 of the sorted fields with SHA256(bot token), `auth_date` within 24 hours | bot token from a `:sign_in` connection |

Telegram gives no email: its identity has `email: nil` and never links
by email (D3).

## D3. Linking

An identity is found by `{provider, subject}`. A new one joins an
account only when its email is verified and equal to a verified email of
that account; otherwise a new account is made. A signed-in visitor links
another identity from the account page. A provider that reports an
email unverified never links.

## D4. Sessions

`VisitorSignIn.Session` is a plug: the cookie is bound to the host,
`HttpOnly`, `Secure`, `SameSite=Lax`, signed with
`HKDF(host_secret, "visitor-session")`, sliding 60 days, and holds a
session id stored server-side so `end_all(account)` signs a visitor out
everywhere on their next request.

## D5. Where the parts live

| Part | Place |
|---|---|
| Behaviour, providers, linking rules, session plug, contract suite | `visitor_sign_in`, open |
| Ecto store and templates a generated application takes | `visitor_sign_in`, open |
| `:sign_in` connections, credentials, checks before activation | Lagrange kernel |
| Members, spaces, pages, words | each product |

## Reuse record (Principle XI)

| Need | Looked at | Taken |
|---|---|---|
| OIDC client | `assent`, `oidcc`, `ueberauth_google` | `assent`: PKCE and nonce, no Plug pipeline imposed, works without Ash |
| Mail link | `phx.gen.auth` magic link, AshAuthentication `magic_link` | `phx.gen.auth`'s token scheme, kept framework-free |
| Telegram check | none maintained | New, 30 lines over `:crypto` |
| Platform accounts | AshAuthentication strategies | kept; Telegram added as a custom strategy over the package's provider |

## Forward review

### Related changes

- `offer-payments-and-sign-in-as-connections`: required for the second
  version; supplies the `:sign_in` direction whose connections hold the
  Google and Telegram credentials.
- Axonn `sign-visitors-in-on-sites`: follows; builds site-member sign-in
  on this package.
- `connect-an-organization-to-outside-providers`: required; the
  connection resource that carries the credentials.

### Options

Two-way door: the package is new and open, the kernel change is an
addition, and a product can still use AshAuthentication or `phx.gen.auth`
directly.
Rejected: AshAuthentication for visitors, because generated applications
carry no Ash (Context); `ueberauth_google` and `oidcc` (Reuse record).

### Load and time budget

Sign-in is a rare, human-paced action. A mail link costs one hashed-token
insert and one mail; Google adds one JWKS fetch, cached by `assent`; the
session plug adds one indexed lookup of the session id per request.

### Complexity

All steps are O(1) per sign-in: one token lookup, one identity lookup by
`{provider, subject}`, one account lookup for linking. `end_all(account)`
is O(sessions of that account).

### Resource bounds

At most 3 mails per address per 15 minutes; a token lives 15 minutes and
is single use; a Telegram answer is accepted for 24 hours; a session
slides to 60 days. Expired tokens and sessions are removed by the store's
periodic cleanup.

### Recursion and re-entry

A used or replayed answer is refused by every provider
(`accounts/FR-097/S1`); a mail scanner opening the link spends nothing
because the token is spent only on the confirmation button
(`accounts/FR-098/S1`). Linking is idempotent for the same
`{provider, subject}`.

### Failure and degraded mode

A provider outage or a bad answer returns `{:error, term}` and the visitor
sees a retry or the other method; mail-link sign-in needs no outside
provider. A failed JWKS fetch refuses the Google sign-in and never
accepts an unchecked token.

### Security and tenancy

Mail answers are alike whether the address is known. Google checks PKCE,
state, nonce, `iss`, `aud` and `exp` (`accounts/FR-099`); Telegram checks
the HMAC and `auth_date` (`accounts/FR-100`). Linking needs both emails
verified and equal (`accounts/FR-101`). The session cookie is bound to
one host and signed with a key derived from that host's secret
(`accounts/FR-102/S1`), so a cookie on another host is refused.

### Public interface

New open package `visitor_sign_in`: the `VisitorSignIn.Provider`
behaviour, `MailLink`, `Google`, `Telegram`, `VisitorSignIn.Session`,
linking rules and `VisitorSignIn.ProviderCase`. In the kernel, a Telegram
strategy beside the existing `Lagrange.Accounts.SignIn` strategies.

### Observability

Each sign-in start and finish logs the provider, host and outcome
(`:expired`, `:replayed`, `:invalid`) without tokens or secrets;
refusals are countable by outcome.

### Second and third step

Apple, VK or Yandex are one more provider module passing the same
contract suite. A platform-run OAuth broker for shared clients is the
later change named in the proposal's Non-Goals.
