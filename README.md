# VisitorSignIn

Signs a web application's visitors in, with no framework beyond Plug:

- one provider behaviour, `VisitorSignIn.Provider`: `start/2` begins a
  sign-in, `finish/2` turns the provider's answer into an identity
  `%{provider, subject, email, email_verified?, name}`;
- a contract suite, `VisitorSignIn.ProviderCase`, that every provider
  passes: an answer used twice, past its time or altered is refused;
- providers: a mail link, Google (OpenID Connect over `assent`) and
  Telegram's login widget;
- linking by verified email only, and a session cookie bound to one host.

## Installation

```elixir
def deps do
  [{:visitor_sign_in, "~> 0.1"}]
end
```

## A provider's contract

```elixir
defmodule MyProviderTest do
  use VisitorSignIn.ProviderCase, async: true, provider: MyProvider, ttl: 900

  def answer(_context), do: {valid_params, ctx}
end
```

## License

MIT, see `LICENSE`.

## Tests

`mix test` runs every test but the database store's; set `DATABASE_URL`
to a PostgreSQL server to run `VisitorSignIn.Store.Ecto`'s as well.
