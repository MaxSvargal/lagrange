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

- `offer-payments-and-sign-in-as-connections`: depends on it; Google and
  Telegram take credentials from a `:sign_in` connection.
- `put-generic-parts-on-the-platform`: the rule (1 and 9) it is placed by.
- `keep-members-pages-behind-sign-in`: independent; it closes a
  generated application's pages behind its own accounts, not visitors'.

### Options

One-way door: a security boundary, the session cookie and the identity
store an exported application takes as stored data, and the provider
behaviour products implement.

Criteria, in order: refuses a replayed, expired or altered answer; runs
in an exported application without Ash or Lagrange (rule 9); one
behaviour for mail link, Google, Telegram and later providers; reuse.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| An open `visitor_sign_in` package, OIDC over `assent` | one package, Telegram in the kernel | one provider module per provider, run by `ProviderCase` | a wrong behaviour shape is versioned | ~1500 |
| AshAuthentication strategies (reuse of the platform's accounts) | small in Lagrange | exports cannot run it | breaks rule 9: exported applications carry no Ash | ~600 |
| `phx.gen.auth` per generated application, providers in Axonn | none in Lagrange | each product adds Google and Telegram again | each copy's checks drift | ~1000 per product |
| Chosen: the open `visitor_sign_in` package | | | | |

Switch if: a provider cannot answer `start/2` and `finish/2` with the
identity of D1.

### Load and time budget

`VisitorSignIn.Session` runs on every visitor request: one cookie
signature check and one session read by id. A sign-in adds one mail or
one provider round trip and, for Google, a JWKS fetch. No
measured baseline: the package is not built.

### Complexity

O(1) per request; O(identities of one account) per link check, a
handful.

### Resource bounds

No process of its own. Tokens and sessions are
rows: a mail token expires in 15 minutes, a session slides 60 days, and
mails are capped at 3 per address per 15 minutes.

### Recursion and re-entry

A second press of a mail link or a replayed provider answer is refused
(`accounts/FR-097/S1`). A sign-in starts no other sign-in.

### Failure and degraded mode

A provider that is down or a connection that is paused fails that
provider's button; the mail link and existing sessions keep working. An
expired or spent link is refused and the visitor asks for another. An
unknown address is answered like a known one.

### Security and tenancy

The cookie is bound to one host and signed with a key derived from the
host's secret, so it never opens another host (`accounts/FR-102/S1`).
Mail tokens are stored hashed and spent only by the button. Google
checks PKCE, state, nonce, `iss`, `aud` and `exp`; Telegram checks the
bot's HMAC and `auth_date`. An identity links only by verified, equal
emails. Credentials come from the tenant's `:sign_in` connection.

### Public interface

New: the `visitor_sign_in` package (the provider behaviour, `MailLink`,
`Google`, `Telegram`, linking, `VisitorSignIn.Session`, `ProviderCase`,
an Ecto store) and Telegram on the platform's sign-in. The platform's
password and passkey strategies are unchanged.

### Observability

Tokens, identities and sessions are rows in the store; `finish/2`
answers a refusal by reason (`:expired`, `:replayed`, `:invalid`), which
a product logs (a refusal without the token, `accounts/FR-099/S1`) and
counts; a rise in refusals is the alarm.

### Second and third step

Axonn's `sign-visitors-in-on-sites` builds on it; Google and Telegram
follow in version 2, and a platform-run OAuth broker for managed hosts
is a later change. At 10x providers, each is one module passing
`ProviderCase`.

### Grounding

`packages/lagrange_kernel/lib/lagrange/accounts/sign_in.ex:9`.
