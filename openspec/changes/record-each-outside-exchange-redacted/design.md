## Context

See proposal.md - Why. What exists:

- `Lagrange.Http.request/3` (`packages/lagrange_kernel/lib/lagrange/http.ex:29-38`)
  is the platform's one way to call an outside service (`agents/FR-318`):
  capped body, capped wait, no retry, a failure kind
  (`:unreachable | :unauthorized | :too_large | :refused`, `:13-14`). Its
  only log line is the size warning (`:52-53`). Error reasons carry the
  response body or the transport exception unmasked (`:56-67`).
- `Lagrange.Http.Destination` (`http/destination.ex`) checks where a call
  may go; unchanged here.
- Redactors: `UnisenderGo.Credential.redact/1`
  (`mailer/unisender_go/credential.ex:85-93`, one value, inspected term),
  `Lagrange.Engine.Executor.Recording.Secrets`
  (`lagrange_engine/lib/lagrange/engine/executor/recording/secrets.ex:1-25`, patterns and exact
  values), `Lagrange.ModelAccess.Cli.Redact` (exact values over bytes),
  `Lagrange.Hosting.Publish.Redaction`. None knows encodings or body keys.
- Retention: `platform/FR-026` (`openspec/specs/platform/spec.md:428`) and
  the `Lagrange.Resource.Actions.Prune` generic action
  (`lagrange_resource/lib/lagrange/resource/actions/prune.ex`), scheduled as
  in `outbox/signal_receipt.ex:44`.
- Webhook endpoints admit members by `Lagrange.Webhooks.Checks.Member`
  (`webhooks/endpoint.ex:39-44`); `Lagrange.Accounts.Checks.ProductAllows`
  (`accounts/checks/product_allows.ex`) adds the product's authority
  (`accounts/FR-056`) to a member check.

## Goals / Non-Goals

**Goals:**

- One entry per logged call, independent of the caller's transaction.
- One redactor that knows encodings and sensitive keys, pure and
  property-tested.
- No secret in an entry, a returned error or a log line of the call path.

**Non-Goals:**

- Request or response bodies in full: summaries are capped at 4 KB each.
- Migrating the four existing redactors.

## Decisions

**D1. A kernel domain `Lagrange.Integrations` with
`Lagrange.Integrations.ExchangeLogEntry`, tenant by attribute.** Fields:
`connection_id` (uuid, nullable, no relationship yet), `message_ref`
(string, nullable), `operation` (atom), `request` and `response` (maps:
method, URL, headers, body excerpt; status, headers, body excerpt),
`duration_ms`, `outcome` (`:ok` or the `Lagrange.Http` kind), `inserted_at`.
Create-only; no update action. `connect-an-organization-to-outside-providers`
adds the `belongs_to :connection`. Alternative: a generic audit table.
Rejected: the shape and the reads are specific to outside calls, and the
retention differs.
Enforcement: `platform/FR-284/S1`, `platform/FR-287/S1`.

**D2. The entry is written outside the caller's transaction.** When the
repo reports a transaction in progress, `ExchangeLog.write/1` inserts from
a task under `Lagrange.Platform.Config.task_supervisor/0` (`platform_config.ex:64`), which checks out its own
connection, and awaits it with a 2 s timeout; otherwise it inserts inline.
A failed write logs a warning and never fails the call. Alternative:
`after_transaction` buffering. Rejected: `request/3` is often called outside
any changeset, and a buffered entry dies with a crashed caller. Tests allow
the task's process in the SQL sandbox.
Enforcement: `platform/FR-284/S2`.

**D3. `Lagrange.Http.Redact.redact(term, opts)` is pure.** Options:
`secrets:` (values), `keys:` (extra sensitive keys). For each secret it
masks the plain value, `URI.encode_www_form/1`, `URI.encode/1`,
`Base.encode64/1` with and without padding, `Base.url_encode64/1`, and the
Basic credential `Base.encode64("user:" <> secret)` when the user is
known. Sensitive headers by default: `authorization`,
`proxy-authorization`, `cookie`, `set-cookie`, `x-api-key`. Sensitive keys
by default: `password`, `passwd`, `secret`, `token`, `api_key`, `apikey`,
`access_token`, `refresh_token`, `client_secret`, matched case-insensitively
in JSON maps, form pairs and query pairs. The marker is `[REDACTED]`, the
same as the existing redactors. Secrets shorter than 4 bytes are not
masked by value (they would carpet the text); the key rules still apply.
Enforcement: `platform/FR-285/S1` to `S3`.

**D4. `request/3` takes `log:` and masks what it returns.** With `log:
%{tenant_id, connection_id, message_ref, operation, secrets, keys}` it
times the call, builds the summaries, redacts them, writes the entry (D2)
and, on failure, returns the error with `reason` passed through
`redact/2`; its size warning is redacted too. Without `log:` nothing
changes. Alternative: a Req step. Rejected for now: the error masking
needs the answer mapping `request/3` already owns; a step can come later
without changing the option.
Enforcement: `platform/FR-286/S1`, `platform/FR-284/S3`, `platform/FR-288/S1`.

**D5. Reads and retention.** `for_connection` and `for_message` read
actions, keyset paged, newest first; policy
`authorize_if({Lagrange.Accounts.Checks.ProductAllows, member:
ActorIsOrganizationMember})` (`accounts/checks/product_allows.ex:1-14`,
`accounts/FR-056`), so any member reads unless the product's authority
narrows it, plus Ash attribute tenancy. Connections use the same check.
Alternative: `Lagrange.Webhooks.Checks.Member`. Rejected: it gives the
product no say, and the log shows what a provider was sent. `:prune`
destroy for entries older than `exchange_log_retention_days` (default 30)
and an AshOban schedule, per `platform/FR-026`.
Enforcement: `platform/FR-287/S1` and `S2`.

### Reuse record

- `Lagrange.Http.request/3`: extended with one option.
- `UnisenderGo.Credential.redact/1`, `Recording.Secrets`,
  `ModelAccess.Cli.Redact`, `Hosting.Publish.Redaction`: read; their
  marker reused; none adopted because none handles encodings or keys.
- `Lagrange.Resource.Actions.Prune` and the AshOban schedule pattern
  (`outbox/signal_receipt.ex:44`): reused for retention.
- `Lagrange.Accounts.Checks.ProductAllows` with
  `ActorIsOrganizationMember`: reused for reads (D5);
  `Lagrange.Webhooks.Checks.Member` considered.
- Req's own `:redact_auth` option: considered; it covers only the
  Authorization header of Req's inspect, not bodies or errors.
- RESHER change 08's exchange log and redactor: the shape's source.

## Risks / Trade-offs

- [A secret the context does not name, under a key the platform does not
  know] -> it reaches the entry; `keys:` lets a product name more, and the
  guide says to pass every credential the call carries.
- [The extra write slows each call] -> one insert, a few ms; under load
  the task pool bounds concurrency.
- [The 2 s await times out] -> the entry may be lost; a warning names the
  operation, never the summary.

## Migration Plan

One migration creates the table. Rollback drops it; callers that pass
`log:` must be released after this change and rolled back before it.

## Open Questions

- The default retention (30 days proposed); a default only.

## Forward review

### Related changes

`mix gatehouse.openspec.related "redact secret outside call log exchange"`:
`agents/FR-318` (the call path, extended), `agents/FR-422` (recording
redaction, unchanged), `read-bounces-back-into-the-outbox` (uses
`Credential.redact/1`; may move to `Redact` later). Siblings:
`connect-an-organization-to-outside-providers` depends on this change and
`encrypt-connection-credentials-at-rest` (whose `reveal/2` values a
provider passes in `secrets:`).

### Options

One-way door: the `log:` option, the entry's stored shape and the
redactor's defaults are a public interface and stored data.

Criteria, in order: no secret leaves masked paths; the entry survives
rollback; one option for products; no new dependency.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A. Extend `Lagrange.Http.request/3` with `log:` and a pure redactor (chosen) | medium | one insert per call | key defaults miss a provider's field | ~400 |
| B. Telemetry handler on Req events writing entries | medium | same | errors returned to callers stay unmasked | ~350 |
| C. Each product logs; the platform ships only `Redact` | low | N logs, N shapes | the RESHER duplication repeats | ~150 |
| Choice | A | | | |

Switch if: a product needs streaming bodies logged; then a Req step
replaces the wrapper behind the same option.

### Load and time budget

One insert per logged call, off the request path in practice (providers
are called from outbox runs and jobs). Redaction is linear in the summary,
bounded at 4 KB per side.

### Complexity

O(S x B) per call in secrets S and summary bytes B (B at most 8 KB).

### Resource bounds

One short task per logged call inside a transaction, under the kernel's
task supervisor; summaries capped at 4 KB each; rows pruned after the
retention age.

### Recursion and re-entry

Writing an entry makes no outside call and has no effects.

### Failure and degraded mode

A failed entry write logs a warning and the call's result is unchanged.
A redactor bug is caught by the property test before release.

### Security and tenancy

Entries are tenant by attribute; reads require membership. Secrets are
masked before storage, in returned errors and in log lines; the stored
summary is capped so a provider echoing a large body cannot fill the
table.

### Public interface

Consistent with the set: a provider adapter (from
`connect-an-organization-to-outside-providers`) gets a context whose
`request/2` sets `log:` for it, so most products never write `log:` by
hand; a direct caller does:

```elixir
# Lagrange.Http
@type log_context :: %{
        required(:tenant_id) => Ash.UUID.t(),
        required(:operation) => atom(),
        optional(:connection_id) => Ash.UUID.t(),
        optional(:message_ref) => String.t(),
        optional(:secrets) => [String.t()],
        optional(:keys) => [String.t()]
      }
@spec request(atom(), keyword(), log: log_context(), cap: pos_integer()) ::
        {:ok, Req.Response.t()} | {:error, error()}

# Lagrange.Http.Redact
@spec redact(term(), secrets: [String.t()], keys: [String.t()]) :: term()

# Lagrange.Integrations (code interfaces, actor is a member)
@spec exchanges_for_connection(Ash.UUID.t(), keyword()) :: {:ok, Ash.Page.Keyset.t()} | {:error, term()}
@spec exchanges_for_message(String.t(), keyword()) :: {:ok, Ash.Page.Keyset.t()} | {:error, term()}
```

```elixir
# Reelsberry calls a payout provider directly:
Lagrange.Http.request(:payouts, [method: :post, url: url, json: body, auth: {:bearer, token}],
  log: %{tenant_id: org.id, operation: :create_payout, message_ref: payout.id,
         secrets: [token], keys: ["iban"]})
```

The product writes: the log context, or nothing when it uses a provider
context. It gets for free: the entry, masking in every encoding, masked
errors and logs, reads, tenant isolation and retention. Extension points:
`keys:` for product-specific sensitive fields; `operation` and
`message_ref` are free-form; the product's authority
(`Lagrange.Accounts.Authority`, `accounts/FR-056`) decides which members
read entries. Compatibility: `request/3` without `log:` is
unchanged.

### Observability

Telemetry `[:lagrange, :http, :exchange]` with port, operation, outcome and
duration; `[:lagrange, :http, :exchange_log_failed]` when an entry cannot
be written. The alarm is a non-zero rate of the latter.

### Second and third step

Next: connections reference entries and show "last error" from the newest
failed one; the four older redactors call `Redact`. At 10x calls the table
grows linearly and the retention keeps it bounded; a partition by month is
the step after.

### Grounding

`lagrange_kernel/lib/lagrange/http.ex:13-67`, `mailer/unisender_go/credential.ex:85-93`,
`lagrange_engine/lib/lagrange/engine/executor/recording/secrets.ex:1-25`,
`lagrange_model_access/lib/lagrange/model_access/cli/redact.ex:1-20`,
`lagrange_resource/.../actions/prune.ex`, `outbox/signal_receipt.ex:44`,
`webhooks/endpoint.ex:39-44`, `openspec/specs/platform/spec.md:428`.
