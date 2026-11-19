## Context

See proposal.md - Why. What exists:

- The product declaration has one section per concern, each a list of
  `entity :name, role: Module` (`packages/lagrange_kernel/lib/lagrange/product/dsl.ex`):
  `subject :x, sender:` and `channel :x, adapter:` (`:101-137`),
  `meter :x, unit:` (`:147-168`), `source :x, verifier:` (`:170-185`), and a
  `billing` section with `payments:` (`:76-85`). `Lagrange.Product.Declaration`
  caches it and filters entries at load (`product/declaration.ex:29-47`,
  `available?/1` at `:92-95`).
- Payments: one provider interface (`billing/FR-001`) and a tenant's
  choice among configured providers (`billing/FR-030`); release-level
  providers, not per-tenant credentials.
- The webhook endpoint's failure run: `failure_count` (`webhooks/endpoint.ex:97-101`),
  `succeeded`/`failed` (`:161-171`), `disable` at a configured limit
  (`:173-183`, `webhooks/effects/deliver_webhook.ex:19,155`), and an effect
  mailing members (`webhooks/endpoint.ex:49-55`).
- A one-active-per-key partial identity: `identity_wheres_to_sql(unique_active_tenant_provider:
  "status = 'active'")` with `AshStateMachine`
  (`lagrange_model_access/lib/lagrange/model_access/credential.ex:38,54-57`).
- Policies that defer to the product: `Lagrange.Accounts.Checks.ProductAllows`
  (`accounts/checks/product_allows.ex:1-14`, `accounts/FR-056`).
- Platform subjects: `@platform_subjects [:member_joined, :payment_due]`
  (`lagrange_kernel/lib/lagrange/product.ex:12`).
- Siblings this change builds on: `secrets do` and `reveal/2`
  (`encrypt-connection-credentials-at-rest`), `Lagrange.Http.request/3`
  with `log:` (`record-each-outside-exchange-redacted`), the `Notify`
  effect (`keep-in-app-notifications-in-an-inbox`) and `available_for?/1`
  (`declare-default-channels-per-subject`).

## Goals / Non-Goals

**Goals:**

- A product offers a provider by one declaration line and one adapter.
- Connections, their states, defaults, credentials, logging and pausing are
  the platform's, the same for every product and direction.
- A notification channel backed by a connection.

**Non-Goals:**

- Retries, receipts, polling and rate limits (later changes, see Second
  and third step).
- Moving webhook endpoints or payment providers onto connections.

## Decisions

**D1. An `integrations` section in the product declaration, two
entities.** `direction :name, adapter: M` (a `Lagrange.Integrations.Direction`)
and `provider :name, direction: :d, adapter: M, stub?: false` (a
`Lagrange.Integrations.Provider`). The kernel declares `:sms` and `:mail`
directions itself, so a product names them without declaring. A verifier
fails the compile for an adapter missing a callback or a provider naming an
undeclared direction. `Declaration.providers/1` drops stubs when the
release env is `:prod`, like `available?/1` drops channels. Alternative: a
runtime registry module per product (RESHER's). Rejected: the declaration
is how every other role is named, and it gives compile-time checks.
Enforcement: `platform/FR-289/S1` and `S2`, `platform/FR-295/S2`.

**D2. `Lagrange.Integrations.Connection`, tenant by attribute, with
`AshStateMachine`.** States `:draft`, `:active`, `:paused`, `:archived`;
transitions `activate` and `resume` (draft or paused to active, with a
change that runs `provider.check/1` and fails the action with its reason),
`pause` (with reason), `archive`. `update_settings` and
`replace_credentials` return an active connection to draft. Attributes:
`provider`, `direction`, `name`, `settings` (map, validated by the
provider's `settings_schema/0`), `credentials` (map, a declared secret),
`default?`, `failure_count`, `paused_reason`, `checked_at`. Policies:
`{ProductAllows, member: ActorIsOrganizationMember}`; the product's
authority decides who manages connections. Alternative: one resource per
direction. Rejected: the state and default rules are identical across
directions.
Enforcement: `platform/FR-290/S1` and `S2`, `platform/FR-292/S1` and `S2`.

**D3. One default per direction, by partial identity.** Identity
`one_default_per_direction` on `[direction]` (tenant-scoped) with
`identity_wheres_to_sql(one_default_per_direction: "default = true AND
state = 'active'")`, the model-access pattern. `make_default` clears the
previous default in a `before_action` in the same transaction.
Enforcement: `platform/FR-291/S1`.

**D4. Providers get a context, never the record.** `Lagrange.Integrations.Context`:
`tenant_id`, `connection_id`, `provider`, `settings`, `secrets` (the
revealed credentials map), `reference` (a stable client id for the
message, the same on every attempt, or nil for `check/1`; a provider that
can SHOULD send it to its service as the client message id), and
`Context.request(ctx, operation, req_opts)`,
which calls `Lagrange.Http.request/3` with `log: %{tenant_id,
connection_id, operation, secrets: Map.values(secrets), keys:
provider.sensitive_keys()}`. `deliver/2` returns `{:ok,
%Receipt{external_id, status, parts}}` or `{:error, %Failure{reason,
retry_after, permanent?, needs_person?}}`. Alternative: hand the adapter
the connection. Rejected: an adapter could then log or store the
encrypted map, and the logging would be each adapter's choice.
Enforcement: `platform/FR-292/S3`, `platform/FR-295/S1`.

**D5. `Lagrange.Integrations.deliver(tenant_id, direction, message, opts)`
is the one entry.** It picks the named connection or the default (D3),
refuses if not active, if the provider is a stub in prod, or if none
exists; reveals credentials once; calls `provider.deliver/2`; then runs
`record_success` or `record_failure` on the connection. `record_failure`
increments `failure_count` atomically and transitions to `:paused` when
`needs_person?` or the count reaches `config :lagrange_kernel,
Lagrange.Integrations, failure_limit:` (default 5); the pause carries an `effects` entry running
`Lagrange.Accounts.Notification.Notify` with subject
`:integration_failing`, so the notification commits with the pause and is
sent once.
Alternative: count failures in the exchange log. Rejected: the log is
pruned and written outside transactions; the count must be transactional.
Enforcement: `platform/FR-291/S2`, `platform/FR-293/S1` to `S3`.

**D6. A kernel SMS channel adapter.** `Lagrange.Integrations.Channels.Sms`
implements the notification `Channel` port: `deliver/3` calls D5 with
direction `:sms`; `available_for?/1` answers whether the organization has
an active default SMS connection (one indexed read). A product declares
`channel :sms, adapter: Lagrange.Integrations.Channels.Sms`. The SMS text is
the sender's rendered title, cut to the product's configured part limit
by `Directions.Sms.segments/1`.
Enforcement: covered by `accounts/FR-093` (the fallback) and
`platform/FR-295/S1`.

**D7. `Lagrange.Integrations.Directions.Sms.segments/1`.** GSM 03.38 basic
set counts 1, its extension table (`^{}\[~]|€` and form feed) counts 2,
160/153; any other character switches to UCS-2, 70/67 in UTF-16 code
units.
Enforcement: `platform/FR-294/S1`.

### Reuse record

- The product declaration's `entity :name, role: Module` shape and its
  verifiers: reused for D1.
- `AshStateMachine` and the model-access partial identity
  (`model_access/credential.ex:38,54-57`): reused for D2 and D3.
- `ProductAllows` (`accounts/FR-056`): reused for policies.
- The webhook failure run (`webhooks/endpoint.ex:97-183`): its shape reused; not
  shared code in this change (endpoints keep theirs; Second step).
- `billing/FR-001`'s provider interface: read; not reused, since it is
  payment-specific and release-level.
- `secrets do`, `reveal/2`, `Lagrange.Http.request/3` with `log:`,
  `Notify`, `available_for?/1`: the sibling changes, reused.
- Hex: `ex_sms`-style gateway clients are per provider and belong in
  adapters; no generic connection library fits Ash.

## Risks / Trade-offs

- [A provider's check is slow or flaky] -> activation waits on it with the
  `Lagrange.Http` timeouts (15 s); a flaky check keeps the draft and names
  the reason, which the owner can retry.
- [A burst of failures from a provider outage pauses every organization's
  connection] -> that is the intent; resumption re-checks, and the
  notification tells each organization once.
- [Products add their own directions with incompatible message shapes] ->
  a direction's adapter validates its message; providers are bound to one
  direction.

## Migration Plan

One migration creates the table. The platform subject is added to the
platform's list. Rollback drops the table; products that declared
`integrations` must remove it first.

## Open Questions

- The default failure limit (5 proposed); a default only.

## Forward review

### Related changes

`mix gatehouse.openspec.related "provider connection organization credentials sms"`:
`billing/FR-001` and `billing/FR-030` (payment providers, unchanged),
`webhooks/FR-001` to `FR-005` (the endpoint failure run, unchanged),
`model-access/FR-037` and `FR-039` (organization model keys, a separate
store). Depends on: `encrypt-connection-credentials-at-rest`,
`record-each-outside-exchange-redacted`,
`keep-in-app-notifications-in-an-inbox`,
`declare-default-channels-per-subject`. Later, from the same audit:
`deliver-outbound-messages-with-receipts`, `pace-calls-per-connection`,
`send-organization-mail-through-its-own-smtp-connection`.

### Options

One-way door: the `integrations` declaration, the `Provider` behaviour,
the `Context`, `Receipt` and `Failure` structs, and the connections table
are a public interface and stored data every product and adapter builds on.

Criteria, in order: one way to declare a provider, like every other role;
adapters never see stored credentials; one state machine for all
directions; nothing per product beyond the adapter.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A. Declared providers, kernel connection resource, context-only adapters (chosen) | high | one row per connection, one read per delivery | the behaviour must fit future directions | ~900 |
| B. Extend `billing`'s provider interface to every direction | medium | payment rules leak into SMS | per-tenant credentials do not fit it | ~700 |
| C. A generator that writes the connection resource into each product | low | N copies drift | each product owns security code | ~400 + per product |
| Choice | A | | | |

Switch if: a direction needs two-way sessions (streaming, inbound
messages); then `Provider` gains an optional callback set, not a second
resource.

### Load and time budget

Per delivery: one indexed read for the connection, one reveal (AES-GCM,
microseconds), the outside call, one atomic update. The outside call
dominates; it runs in outbox runs or jobs, off the request path.

### Complexity

O(1) per delivery; listing providers is O(declared providers).

### Resource bounds

No new process. One row per connection; connections per organization are
few (one or two per direction).

### Recursion and re-entry

A pause notifies through `Notify`; a notification on the `:sms` channel
of a paused connection is refused and falls back to email
(`accounts/FR-093`), so a failing SMS connection cannot recurse into
itself.

### Failure and degraded mode

A provider failure fails that delivery with a `Failure`; the caller (a
notification or a product job) sees it. A paused connection refuses
deliveries until resumed; the SMS channel falls back to email meanwhile.
The rest of the organization's connections keep working.

### Security and tenancy

Tenant by attribute, policies through the product's authority, credentials
as declared secrets revealed only in `deliver/4` and `check`, every call
logged masked. Stub providers cannot run in production. A connection id
from another organization reads as missing.

### Public interface

Consistent with the set: declared in the product declaration like
`subject`, `channel`, `source` and `meter`; credentials through `secrets
do`; calls logged through `Lagrange.Http` `log:`; the pause notification
through `Notify`.

```elixir
# Product declaration
integrations do
  direction :pager, adapter: Reelsberry.Integrations.Pager      # product direction
  provider :smsc, direction: :sms, adapter: Resher.Integrations.Smsc
  provider :fake_sms, direction: :sms, adapter: Lagrange.Integrations.Providers.Stub, stub?: true
end

notifications do
  subject :shift_due, sender: Reelsberry.Notices.ShiftDue, default: [:sms, :email]
  channel :sms, adapter: Lagrange.Integrations.Channels.Sms
end
```

```elixir
defmodule Lagrange.Integrations.Provider do
  @callback settings_schema() :: keyword()          # Spark.Options schema
  @callback secret_fields() :: [atom()]
  @callback sensitive_keys() :: [String.t()]
  @callback check(Lagrange.Integrations.Context.t()) :: :ok | {:error, Lagrange.Integrations.Failure.t()}
  @callback deliver(Lagrange.Integrations.Context.t(), message :: map()) ::
              {:ok, Lagrange.Integrations.Receipt.t()} | {:error, Lagrange.Integrations.Failure.t()}
  @callback lookup(Lagrange.Integrations.Context.t(), Lagrange.Integrations.Sent.t()) ::
              {:ok, Lagrange.Integrations.Receipt.t()}
              | :unknown
              | {:error, Lagrange.Integrations.Failure.t()}
  @optional_callbacks sensitive_keys: 0, lookup: 2
end

# %Lagrange.Integrations.Sent{reference: String.t(), external_id: String.t() | nil,
#                             accepted_at: DateTime.t() | nil}
# lookup/2 answers :unknown when the provider has no record of the reference.

defmodule Lagrange.Integrations.Direction do
  @callback validate(message :: map()) :: :ok | {:error, String.t()}
end

# Lagrange.Integrations
@spec deliver(Ash.UUID.t(), atom(), map(), connection: Ash.UUID.t()) ::
        {:ok, Receipt.t()} | {:error, Failure.t() | :no_connection | :paused}
@spec providers(atom()) :: [Lagrange.Product.Provider.t()]
# code interfaces, actor is a member the product's authority allows:
# create_connection/2, activate/2, resume/2, pause/3, archive/2, make_default/2,
# update_settings/3, replace_credentials/3, connections/2

# Lagrange.Integrations.Context
@spec request(t(), atom(), keyword()) :: {:ok, Req.Response.t()} | {:error, Lagrange.Http.error()}

# Lagrange.Integrations.Directions.Sms
@spec segments(String.t()) :: pos_integer()
```

RESHER's SMSC adapter, end to end:

```elixir
defmodule Resher.Integrations.Smsc do
  @behaviour Lagrange.Integrations.Provider
  alias Lagrange.Integrations.{Context, Failure, Receipt}

  @impl true
  def settings_schema, do: [login: [type: :string, required: true], sender: [type: :string]]
  @impl true
  def secret_fields, do: [:password]

  @impl true
  def check(ctx), do: ctx |> call(:balance, %{}) |> then(&(match?({:ok, _}, &1) && :ok || &1))

  @impl true
  def deliver(ctx, %{to: to, text: text}) do
    with {:ok, %{"id" => id}} <- call(ctx, :send, %{phones: to, mes: text, sender: ctx.settings.sender}),
         do: {:ok, %Receipt{external_id: to_string(id), status: :accepted}}
  end

  defp call(ctx, op, params) do
    form = Map.merge(params, %{login: ctx.settings.login, psw: ctx.secrets.password, fmt: 3})
    case Context.request(ctx, op, method: :post, url: "https://smsc.ru/sys/#{op}.php", form: form) do
      {:ok, %{body: %{"error_code" => code} = body}} when code in [2, 4] ->
        {:error, %Failure{reason: body["error"], needs_person?: true, permanent?: true}}
      {:ok, %{body: body}} -> {:ok, body}
      {:error, err} -> {:error, %Failure{reason: Lagrange.Http.describe(err), permanent?: false}}
    end
  end
end
```

A product job then sends with `Lagrange.Integrations.deliver(org_id, :sms,
%{to: phone, text: text}, [])`; notifications on `:sms` need nothing more.

The product writes: one `provider` line per provider, the adapter
(`settings_schema/0`, `secret_fields/0`, `check/1`, `deliver/2`), and its
screens. It gets for free: the connection table, policies through its
authority, tenant isolation, encrypted credentials, the check before use,
one default per direction, the failure run, pause and notification, the
exchange log masked, stubs fenced out of production, the SMS channel with
email fallback, and segment counting.

Extension points: product directions (`direction :x, adapter:`), optional
`lookup/2` and `sensitive_keys/0`, the product's authority for who manages
connections, the `Lagrange.Integrations` `failure_limit` config, and any notification
channel adapter built on `deliver/4`.

### Observability

Telemetry `[:lagrange, :integrations, :deliver]` with provider, direction,
outcome and duration, and `[:lagrange, :integrations, :paused]` with
provider and reason. The alarm is a paused event; the notification tells
the organization, the event tells the operator.

### Second and third step

Next: `deliver-outbound-messages-with-receipts` adds an outbound message
record, backoff from `Failure.retry_after`, `lookup/2` polling and a drain
on resume; `pace-calls-per-connection` adds a per-connection rate;
`send-organization-mail-through-its-own-smtp-connection` adds a `:mail` provider and
routes the kernel's email channel through the default mail connection.
Then webhook endpoints may share the failure-run change. At 10x
connections, nothing per delivery changes; the default lookup stays one
indexed read.

### Grounding

`product/dsl.ex:76-185`, `product/declaration.ex:29-95`, `lagrange_kernel/lib/lagrange/product.ex:12`,
`webhooks/endpoint.ex:49-55,97-183`, `webhooks/effects/deliver_webhook.ex:19,155`,
`lagrange_model_access/lib/lagrange/model_access/credential.ex:38,54-57`,
`accounts/checks/product_allows.ex:1-14`, `openspec/specs/billing/spec.md`
(FR-001 at line 8, FR-030 at line 494), and the audit of RESHER change 08
(gaps 4 to 8).
