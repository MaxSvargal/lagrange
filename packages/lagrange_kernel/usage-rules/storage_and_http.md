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
  `config :lagrange_storage, Lagrange.Storage.Objects` (`endpoint`, `bucket`, `region`,
  `access_key_id`, `secret_access_key`). There are no defaults; an absent
  store is a named refusal.

## A run's directory on this host

- `Lagrange.Storage.Filesystem` derives a run's directory under
  `config :lagrange_storage, Lagrange.Storage.Filesystem, root:`, an absolute path. Never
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

## Logging an outside call

```elixir
Lagrange.Http.request(:smsc, [method: :post, url: url, json: body],
  log: %{
    tenant_id: tenant_id,
    operation: :deliver,
    connection_id: connection.id,
    message_ref: reference,
    secrets: [api_key],
    keys: ["pin"]
  }
)
```

- A call made for an organization passes `log:`; it then leaves one
  exchange entry: organization, connection, message, operation, outcome,
  duration and the request and response summaries (`platform/FR-284`).
  Without `log:` nothing is written and the answer is the same.
- Pass in `secrets:` every credential value the call carries and in `keys:`
  every body or query key of your own that is sensitive. Common keys and
  headers (`password`, `token`, `authorization`, `cookie` and the like) are
  masked without being named. `Lagrange.Http.Redact.redact/2` masks a value
  in its plain, URL-encoded, Base64 and Basic forms with
  `Lagrange.Http.Redact.marker/0`; use it for any other text you log.
- The error a logged call returns, and the warning it logs, are masked
  the same way, so inspecting or reporting it leaks no secret
  (`platform/FR-286`).
- Members read entries with `Lagrange.Integrations.exchanges_for_message/3`
  and `Lagrange.Integrations.exchanges_for_connection/3`, organization
  first, newest first, within their own organization only
  (`platform/FR-287`).
- Entries are pruned after
  `config :lagrange_kernel, Lagrange.Integrations, exchange_log_retention_days:`
  (30 by default). `Lagrange.Integrations.ExchangeLog` writes them; a
  failed write is a warning and never fails the call. The product writes
  the log context; it never writes an entry itself.

## Small helpers

- `Lagrange.Poll.until/2` asks again until an answer or a deadline
  (`:timeout_ms` and `:every_ms` are required). Never write a sleep loop.
- `Lagrange.AdvisoryLock.with_lock/4` holds a transaction-scoped Postgres
  lock. Use it, never a session lock or a process lock, to serialise work
  across nodes.
- `Lagrange.Slug.hyphenate/1` names files and records.
