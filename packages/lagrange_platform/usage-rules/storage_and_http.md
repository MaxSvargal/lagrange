# Storage, assets and outbound HTTP

## A project's files are assets

```elixir
{:ok, asset} =
  Lagrange.Assets.store_upload(project_id, "logo.png", bytes, scope: scope)

{:ok, %{body: bytes, content_type: _type}} = Lagrange.Assets.read_asset(asset)
:ok = Lagrange.Assets.remove_asset(asset, scope: scope)
```

- Write bytes through `Lagrange.Assets` (`store_upload/4`,
  `store_referenced/4`, `store_generated/4`). It inspects, reserves, puts
  and stores in that order; never call `Lagrange.Storage.Objects.put/4`
  yourself.
- A failed put leaves a `:reserved` row on purpose. Do not clean it up.
- `remove_asset/2` deletes the object first and the record last. On
  `{:error, _}` the record is still there; retry, do not delete the row.

## Object keys are derived, never supplied

- `Lagrange.Storage.Objects.key/1` derives `<tenant_id>/assets/<asset_id>`
  from the asset's identity. Never build a key from strings.
- A body over `Lagrange.Storage.Objects.max_bytes/0` is refused, never
  truncated.
- `{:error, :object_not_found}` and an empty body are different answers.
- The store is configured at runtime under
  `config :lagrange_platform, Lagrange.Storage.Objects` (`endpoint`, `bucket`, `region`,
  `access_key_id`, `secret_access_key`). There are no defaults; an absent
  store is a named refusal.

## A run's directory on this host

- `Lagrange.Storage.Filesystem` derives a run's directory under
  `config :lagrange_platform, Lagrange.Storage.Filesystem, root:`, an absolute path. Never
  join a tenant or run id onto a path yourself.

## Outbound HTTP goes through `Lagrange.Http`

```elixir
case Lagrange.Http.request(:acme, method: :get, url: url) do
  {:ok, response} -> {:ok, response.body}
  {:error, error} -> {:error, Lagrange.Http.describe(error)}
end
```

- Every call to an outside service uses `Lagrange.Http.request/3`: the body
  and the wait are capped, nothing is retried, and the error names its kind
  (`:unreachable`, `:unauthorized`, `:too_large`, `:refused`).
- A URL a person, a search or a redirect supplied is checked with
  `Lagrange.Http.Destination.resolve/2` first. Never fetch it unguarded.
- Never make the call inside a transaction; run it from a declared effect.

## Small helpers

- `Lagrange.Poll.until/2` asks again until an answer or a deadline
  (`:timeout_ms` and `:every_ms` are required). Never write a sleep loop.
- `Lagrange.AdvisoryLock.with_lock/4` holds a transaction-scoped Postgres
  lock. Use it, never a session lock or a process lock, to serialise work
  across nodes.
- `Lagrange.Slug.hyphenate/1` names files and records.
