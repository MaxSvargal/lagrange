# visitor_sign_in usage rules

Signs a web application's visitors in through one provider behaviour, with
no framework beyond Plug.

## Entry points

- A provider implements `VisitorSignIn.Provider`: `start/2` begins a
  sign-in, `finish/2` turns the provider's answer into an identity
  `%{provider, subject, email, email_verified?, name}`. The package has a
  mail link, Google and Telegram's login widget under
  `VisitorSignIn.Providers`.
- Every provider passes `VisitorSignIn.ProviderCase`.
- `VisitorSignIn.Linking` links an identity to an account;
  `VisitorSignIn.Session` keeps the signed-in visitor in a cookie bound to
  one host.
- A store is `VisitorSignIn.Store.Ecto` over the application's repo, or the
  memory store in tests.

## Rules

- Link an identity to an existing account by email only when the provider
  verified it; never by an unverified email.
  (advisory: linking is this package's; the linking tests pin it)
- Accept a provider's answer once and before its time; never replay one.
  (advisory: each provider passes `VisitorSignIn.ProviderCase`, which pins it)
