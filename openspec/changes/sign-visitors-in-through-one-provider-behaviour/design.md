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
