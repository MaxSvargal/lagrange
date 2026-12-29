## Why

A product that runs its own host has no way to send mail from it. The
platform's mailer has one production adapter, UnisenderGo, a hosted
provider, and `lagrange_host` has no role that sends mail. RESHER
plans its installation mail on its own machines, Postfix with OpenDKIM
and authenticated SMTP from the application, and moved its host onto
`lagrange_host` roles, so the plan has nowhere to land: an account
mail (a sign-up link, a password reset) would leave unsigned from an
ad hoc relay, or not at all.

`scan-uploads-with-an-antivirus-host-role` already covers the other
host service RESHER needs (clamd); this change does not touch it. No
change in `openspec/changes/` covers outgoing mail.

## What Changes

- A `lagrange_host` role `mail` that installs Postfix as a send-only
  relay and OpenDKIM. A host declares it with `lagrange_mail: true`; a
  host that does not is unchanged.
- The relay listens on loopback submission only. Each product with a
  mail domain gets its own login and may send only from its own
  domain; nothing listens for mail from outside, and no local account
  can relay without a login.
- Each product's mail domain gets a DKIM key, generated on the host
  once, kept in the host's secrets directory so the escrow carries it,
  and every message from that domain leaves signed.
- The host's alerting fires when Postfix or OpenDKIM stops, or when a
  deferred message is older than an hour, naming the recipient domain
  and never the address.
- `mix host.mail_records` prints the DNS records each domain needs (SPF
  mechanism, DKIM key, a starting DMARC record, the reverse name of the
  host's address) and checks what DNS answers, naming what is missing
  or different.
- `lagrange_kernel` gains a relay mail adapter over SMTP. It maps the
  relay's answers to the delivery verdicts the platform already uses
  (refused, unreachable), and a production boot with it and no login
  stops, naming the variable.

## Non-Goals

- Receiving mail: no inbound MX, no mailboxes, no IMAP.
- Sending through an outside provider's smarthost with a login. A host
  may name an unauthenticated relay host; a login for it is a later
  change (design, Open Questions).
- Reading bounces back into the outbox. A message the relay accepted is
  handed on; a later bounce goes to the domain's postmaster.
- Writing DNS records through a provider's API. The task prints and
  checks; a person writes them.
- Mail for guests of a shared host (`lagrange_host_guests`,
  `lagrange_tenants`); only rows of `lagrange_products` get a login.
- Replacing UnisenderGo for a product that uses it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-364`, the mail role, and
  `deployment/FR-365`, the DNS records task.
- `accounts`: adds `accounts/FR-085`, the relay adapter's verdicts and
  its boot check.

## Impact

- `lagrange_host`: role `priv/ansible/roles/mail` and its entry in
  `roles.exs` for the host play; the release environment carries each
  product's relay login; an alerting check; `Mix.Tasks.Host.MailRecords`;
  a Molecule scenario; `usage-rules/hosts.md`.
- `lagrange_kernel`: `Lagrange.Mailer.Relay`, its config rows in
  `Lagrange.PlatformKernel.config_keys/0`, the boot check in
  `Lagrange.PlatformKernel.mailer/1`, and the `gen_smtp` dependency.

## Consumers

- RESHER: `lib/resher/mailer.ex`, set to `Swoosh.Adapters.Local` in
  `config/config.exs` with no production adapter in
  `config/runtime.exs`; its operations design
  (`openspec/changes/90-operate-subscriptions-backups-and-observability/design.md`,
  D14) names Postfix and OpenDKIM with authenticated SMTP. It sets
  `lagrange_mail: true` and its row's `mail_domain`, and configures
  `Lagrange.Mailer.Relay`.
- Axonn: sends account mail through `Lagrange.Mailer.UnisenderGo`; it
  declares no role and keeps that adapter.

Cost: one role (two distribution packages, one SASL database, one key
per domain), one Mix task, one adapter of about a hundred lines over
`Swoosh.Adapters.SMTP`, four config rows, one dependency.
Escape hatch: leave `lagrange_mail` unset and keep the current
adapter; nothing is installed and the kernel's behaviour is unchanged.
