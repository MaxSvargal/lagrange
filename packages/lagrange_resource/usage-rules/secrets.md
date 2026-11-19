# Secrets

A credential the platform keeps for a tenant (an API key, a webhook signing
secret, an access token and its settings) is a declared secret: encrypted at
rest, never returned by an action, read only by platform code.

## Declare it

```elixir
use Ash.Resource,
  domain: MyApp.Integrations,
  data_layer: AshPostgres.DataLayer,
  extensions: [Lagrange.Resource, Lagrange.Resource.Secrets]

attributes do
  attribute :api_key, :string
  attribute :settings, :map
end

secrets do
  secret :api_key
  secret :settings
end
```

- The declaration is the whole job. The attribute becomes
  `Lagrange.Resource.Secrets.Encrypted`, bound to its column, sensitive,
  private and not selected by default. Keep the column `text`.
- Only `:string` and `:map` attributes can be secrets. A secret naming any
  other attribute, or none, fails the compile.
- Never add a policy, a calculation or a field policy to hide the value;
  there is no value on the record to hide.

## Write it, read it

- The product writes the plain value through an action argument or accepted
  attribute, like any other attribute. It is sealed before the row is
  written.
- The product never gets it back. A read that selects the field, by anyone,
  returns a sealed value whose `inspect/1` shows no content.
- Platform code that must use the value (to sign, to call the provider)
  reveals it:

```elixir
require Lagrange.Resource.Secrets

{:ok, api_key} = Lagrange.Resource.Secrets.reveal(connection, :api_key)
api_key = Lagrange.Resource.Secrets.reveal!(connection, :api_key)
```

- `reveal/2` loads the field when the record was read without it, answers
  `{:ok, nil}` for an empty secret and
  `{:error, %Lagrange.Resource.Secrets.Error{}}` for one that does not open
  (a wrong key, a changed row). `reveal!/2` raises that error.
- Each reveal emits `[:lagrange, :secret, :reveal]` with the resource, the
  field, the record id, the calling module and `:ok` or `:error`, never the
  value. Attach to it to audit who reads secrets.
- `Lagrange.Resource.Secrets.declared/1` lists a resource's secret fields.
- To show a new secret once (a generated signing secret), put the plain value
  in the action result's metadata in an `after_action`; it is not stored
  anywhere else in clear.

## The key

- `LAGRANGE_SECRET_KEY`: 32 bytes, Base64. Make one with
  `openssl rand -base64 32`. A production boot without a valid key stops,
  naming the variable; dev and test warn.
- Keep the key with the host's backups, apart from the database dump. A
  database restored without its key holds secrets nobody can open.
- Config: `config :lagrange_resource, Lagrange.Resource.Secrets, key:,
  previous_key:`, read from the variables by the kernel's config keys.

## Rotate the key

1. Make a new key. Set `LAGRANGE_SECRET_KEY` to it and
   `LAGRANGE_SECRET_PREVIOUS_KEY` to the old one, and restart. Reads open
   values under either key.
2. Run `mix lagrange.secrets.reencrypt` (in a release,
   `Lagrange.Resource.Secrets.Reencrypt.report/1`). It rewrites every declared
   secret of the product's domains to the new key and prints one line per
   resource. `Lagrange.Resource.Secrets.Reencrypt.run/1` returns the same
   outcome as data.
3. It exits 1 and names `Resource.field id=...` for a value that opens under
   neither key; that value is left byte-identical. Find its key before going
   on.
4. A second run rewrites nothing. Then unset `LAGRANGE_SECRET_PREVIOUS_KEY`.

The rewrite reads each table directly on its resource's repo, so it runs as
a role that row-level security admits on every tenant.
