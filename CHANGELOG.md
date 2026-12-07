# Changelog

## Unreleased

- `VisitorSignIn.Provider`, the behaviour every sign-in provider implements:
  `start/2` and `finish/2`.
- `VisitorSignIn.ProviderCase`, the contract suite a provider passes: an
  answer used twice, past its time or altered is refused.
- `VisitorSignIn.Store`, with `Store.Memory` and `Store.Ecto` (its table
  made by `Store.Ecto.Migration`).
- `VisitorSignIn.Providers.MailLink`: a single-use link valid 15 minutes,
  at most 3 per address per 15 minutes, spent only by the page's button.
- `VisitorSignIn.Linking`: an identity joins an account only by a
  verified, equal email.
- `VisitorSignIn.Session`: a cookie bound to one host, sliding 60 days,
  ended everywhere at once.
- `VisitorSignIn.Providers.Telegram`: the login widget's fields checked
  against the bot's token and taken within 24 hours, once.
- `VisitorSignIn.Providers.Google`: OpenID Connect over `assent` with PKCE,
  a state and a nonce bound to the browser; a refusal is logged without the
  token.
