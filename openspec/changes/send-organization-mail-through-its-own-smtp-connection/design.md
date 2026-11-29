## Context

`connect-an-organization-to-outside-providers` (approved, being built)
gives the kernel `:mail` direction, `Lagrange.Integrations.Connection`
with declared providers, `check/1` on activation, `Context`, `Receipt` and
`Failure`. `encrypt-connection-credentials-at-rest` keeps declared secrets
encrypted. `record-each-outside-exchange-redacted` logs HTTP exchanges
through `Lagrange.Http`'s `log:`. The platform mails through
`Lagrange.Mailer` (Swoosh) with `Lagrange.Mailer.Identity.from/0`; the
approved `send-mail-through-a-host-mail-relay` adds `Lagrange.Mailer.Relay`
over `Swoosh.Adapters.SMTP` and gen_smtp, with an answer mapping in its D7.

Notifications by email go through
`Lagrange.Accounts.Notification.Channel.mail/3`, which calls
`Declaration.adapter(:email) || Lagrange.Accounts.Notification.Mail` with
only `:action`: the adapter does not learn the organization.

RESHER change 08 (design "SMTP", SCR-003) describes the provider this
change moves into the platform; its presets stay RESHER data.

## Goals / Non-Goals

**Goals:**

- An organization's own SMTP account as a connection, checked on
  activation, credentials encrypted.
- Verified TLS, never an unverified fallback.
- Notifications by the organization's mail when it has one, with the
  platform mailer as fallback; sign-in mail never leaves it.

**Non-Goals:**

- Presets, DKIM, inbound mail, bounces, the platform relay.

## Decisions

**D1. A kernel provider over Swoosh's SMTP adapter.**
`Lagrange.Integrations.Providers.Smtp` implements `Provider`:
`settings_schema/0` (`relay`, `port` 1 to 65535, `tls` `:ssl` or
`:starttls`, `username`, `from_address`, `from_name`), `secret_fields/0`
`[:password]`, `check/1` and `deliver/2`. `deliver/2` builds a
`%Swoosh.Email{}` from the message map (`to`, `cc`, `subject`, `text`,
`html`, `attachments`), sets From from the settings and `Message-ID:
<reference@from-domain>` from `Context.reference` when the deliver draft
has landed (else from the connection and key), and calls
`Swoosh.Adapters.SMTP.deliver/2` with `auth: :always`, `retries: 0`,
`no_mx_lookups: true`, `ssl: true` for `:ssl` or `tls: :always` for
`:starttls`. `check/1` opens a session with `:gen_smtp_client.open/1`,
logs in and closes, sending nothing. Alternative: write an SMTP client.
Rejected: gen_smtp is already chosen by the relay change. Enforcement:
`FR-306/S1`, `FR-307/S1`.

**D2. TLS always verified.** `tls_options` and `sockopts` carry `verify:
:verify_peer`, `cacerts: :public_key.cacerts_get()`,
`server_name_indication` set to the relay name and `customize_hostname_check:
[match_fun: :public_key.pkix_verify_hostname_match_fun(:https)]`. No
setting turns it off; a test passes its own CA through
`config :lagrange_kernel, Lagrange.Integrations.Providers.Smtp, cacerts:`.
Alternative: an "allow self-signed" setting. Rejected: a silent downgrade
an owner cannot judge. Enforcement: `FR-307/S2`.

**D3. The relay name is resolved and checked first.** Before `check/1` or
`deliver/2` connect, the relay name is resolved and each address passed to
`Lagrange.Http.Destination.refused_class/1`; a private, loopback or
link-local address refuses with "address not allowed". The connection is
made to the checked address with the name kept for SNI, so a rebinding
DNS answer cannot redirect it. Enforcement: `FR-306/S2`.

**D4. One answer mapping, shared with the relay.** `Lagrange.Mailer.Smtp`
holds `verdict/1` over gen_smtp answers and `redact/2`. For the provider:
`{:ok, reply}` is `{:ok, %Receipt{external_id: queued_id(reply), status:
:accepted}}`; 535 and 530 are `Failure{permanent?: true, needs_person?:
true}`; other 5xx `Failure{permanent?: true}`; 4xx, `:network_failure`, a
TLS error and a timeout are `Failure{permanent?: false}`. The relay's D7
keeps its own return shape through a thin wrapper over the same
classification. Whichever of this change and
`send-mail-through-a-host-mail-relay` is built second extracts the module
from the first (orchestrator, 2026-11-19); the relay change carries the
same note in its SCR
`send-mail-through-a-host-mail-relay/scr/001-the-smtp-answer-mapping-has-a-second-user.md`.
Alternative: a copy in each. Rejected: two mappings drift on the next
code. Enforcement: `FR-308/S1`.

**D5. Non-HTTP exchanges are logged through the context.**
`Context.record(ctx, operation, summary, fun)` runs `fun`, times it, and
writes an `ExchangeLogEntry` through the sibling's `ExchangeLog.write/1`
with `summary` passed through `Lagrange.Http.Redact.redact/2` and the
connection's secrets, including the base64 forms of `password` and of
`\0username\0password` (AUTH PLAIN) and `username:password`. The SMTP
summary: relay, port, TLS mode, from, recipient count, size in bytes and
the reply line. Alternative: log in the provider directly. Rejected: every
non-HTTP provider would repeat the redaction rules. Enforcement:
`FR-310/S1`.

**D6. Notifications by the organization's mail.**
`Lagrange.Integrations.Channels.Mail` implements the email channel adapter
behaviour. `Channel.mail/3` passes `tenant_id:` from the recipient when it
has one. The adapter, given a tenant with a default active `:mail`
connection, delivers through `Lagrange.Integrations.deliver/4`; given no
tenant, no connection, or a failed delivery, it delivers once through
`Lagrange.Accounts.Notification.Mail`. Sign-in and account mail
(`Lagrange.Accounts.IdentityMail`) never pass through the channel and
keep the platform mailer. A product opts in with `channel :email, adapter:
Lagrange.Integrations.Channels.Mail`. Alternative: route in
`Lagrange.Mailer` by tenant. Rejected: the platform mailer would read
tenant data and could send sign-in mail through an organization's server.
Enforcement: `FR-309/S1` to `S3`.

### Reuse record

| Need | Reused | Why not new |
|---|---|---|
| SMTP client | `Swoosh.Adapters.SMTP`, gen_smtp | chosen by `send-mail-through-a-host-mail-relay` |
| Answer mapping and redaction | `Lagrange.Mailer.Smtp`, extracted from the relay's D7 | one mapping |
| SSRF guard | `Lagrange.Http.Destination.refused_class/1` | the platform's address rule |
| Masked log | the sibling's `ExchangeLog.write/1` and `Redact.redact/2` | one exchange log |
| Credentials | `secrets do` from `encrypt-connection-credentials-at-rest` | one secret store |
| Platform fallback | `Lagrange.Accounts.Notification.Mail` | the existing email channel |

## Risks / Trade-offs

- An organization's server on a self-signed certificate cannot be
  connected; the owner sees the certificate error. This is chosen (D2).
- gen_smtp's TLS options differ between `ssl` and STARTTLS paths; the test
  server covers both.
- A notification may leave from the platform address when the
  organization's server fails; the person still gets it.

## Migration Plan

No table. `gen_smtp` is added to `lagrange_kernel` if the relay change has
not added it. Products opt in by declaring the provider and the channel
adapter.

## Open Questions

None. The orchestrator decided on 2026-11-19: `Channel.mail/3` passes
`tenant_id:` to every email adapter (D6), and the change built second
extracts `Lagrange.Mailer.Smtp` (D4).

## Forward review

### Related changes

`mix gatehouse.openspec.related "smtp mail organization sender relay
tls"`: `send-mail-through-a-host-mail-relay` and
`send-mail-through-a-smarthost-with-a-login` (the platform's own mail, a
host relay; shares D4), `read-bounces-back-into-the-outbox` (bounces),
`accounts/FR-085` (relay answers), `accounts/FR-093` (fallback to email).
The sibling names this change without `-connection`; its SCR-001
corrects the name to `send-organization-mail-through-its-own-smtp-connection`.

### Options

One-way door: the provider's settings keys and the channel adapter name
are a public interface stored in connections.

Criteria, in order: no unverified TLS; sign-in mail never leaves the
platform; one answer mapping; nothing per product but presets.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A. Kernel provider on Swoosh SMTP, channel adapter with fallback (chosen) | medium | one session per mail | per-mail login cost | ~600 |
| B. Route `Lagrange.Mailer` by tenant | low | tenant reads in every mail | sign-in mail through an organization | ~300 |
| C. Each product writes its SMTP provider | none here | N copies of TLS and redaction | weak TLS in one product | ~500 per product |
| Choice | A | | | |

Switch if: a provider needs pooled SMTP sessions for volume; then
`deliver/2` keeps its signature and holds a session per connection.

### Load and time budget

One SMTP session per mail, 0.3 to 2 s, off the request path in an outbox
run or job.

### Complexity

O(recipients) per mail.

### Resource bounds

No process kept; one socket per delivery, closed after.

### Recursion and re-entry

A failing organization connection may pause through the sibling's
`integration_failing`, which notifies by email; that email takes the
fallback path, so it does not recurse through the failing connection.

### Failure and degraded mode

The organization's server down: notifications fall back to the platform
mailer; customer mail queued through the deliver draft retries.

### Security and tenancy

Password a declared secret, revealed only in `check/1` and `deliver/2`;
TLS verified; the relay address checked against private ranges; the log
redacted including AUTH encodings; a tenant's connection is read only for
that tenant.

### Public interface

```elixir
integrations do
  provider :smtp, direction: :mail, adapter: Lagrange.Integrations.Providers.Smtp
end

notifications do
  channel :email, adapter: Lagrange.Integrations.Channels.Mail
end

Lagrange.Integrations.deliver(tenant_id, :mail,
  %{to: ["client@example.test"], subject: "Invoice 17", text: body}, [])
```

A product ships presets as data, for example
`%{relay: "smtp.example.test", port: 465, tls: :ssl}`, filling the form.

### Second and third step

Second: customer mail through `enqueue/4` with retries and the same
provider. Third: DKIM signing with a per-connection key as a declared
secret.

### Grounding

`packages/lagrange_kernel/lib/lagrange/accounts/notification/channel.ex`
(`mail/3` passes only `:action`),
`packages/lagrange_kernel/lib/lagrange/mailer/identity.ex`,
`send-mail-through-a-host-mail-relay` design D7, RESHER change 08 design
"SMTP".
