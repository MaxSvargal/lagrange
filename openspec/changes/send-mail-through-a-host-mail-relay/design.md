## Context

`lagrange_host` has no role that sends mail (`priv/ansible/roles/roles.exs`
lists accounts, base, toolchain, access, firewall, confinement, storage,
databases, objects, backups, platform, escrow, drift, alerting and
loop_host). `lagrange_kernel` has one production mail adapter,
`Lagrange.Mailer.UnisenderGo`, whose answers are `{:ok, _}`,
`{:error, {:refused, code, message}}` (not retried, `accounts/FR-009`)
and `{:error, {:unreachable, reason}}` (retried), with every reason
passed through `Credential.redact/1`. `Lagrange.PlatformKernel.mailer/1`
is the boot check: an error in `:prod`, a warning elsewhere.

The release environment is written by the platform role's
`release_env.yml`, which reads each name in
`lagrange_generated_env_secrets ++ lagrange_env_extra_secrets` from the
product's `lagrange_secrets_dir`. The escrow collects every file in that
directory. Alerting watches the units in `lagrange_alert_watched_units`.

RESHER's operations design (`90-...`, D14) plans Postfix with OpenDKIM
and authenticated SMTP from the application. It runs one product alone
on its host, so the host play and the tenant play read one inventory.

## Goals / Non-Goals

**Goals:** a host that declares `lagrange_mail: true` sends signed mail
for each product row that names a `mail_domain`, accepts mail only from
those products and only for their own domain, alerts when it stops or
mail is stuck, and a person can learn and check the DNS records the
domains need. The application sends through one adapter whose answers
are the verdicts the outbox already uses.

**Non-Goals:** see the proposal. In particular no inbound mail, no
authenticated smarthost, no bounce reading, no DNS writes, no guests.

## Decisions

### D1. One role, `mail`, in the host play, before `platform`

`roles.exs` gains `{"mail", ~w(mail)}` and the `host` set lists `mail`
after `backups` and before `platform`, so the password file exists when
the platform role writes the release environment. Its `main.yml` starts
with `when: lagrange_mail | default(false) | bool` on an include of the
rest, so a host without it gets no package, unit, file or check
(`deployment/FR-364/S4`).

The rows it serves are `lagrange_mail_rows`:

```yaml
lagrange_mail: false
lagrange_mail_domain: ""
lagrange_mail_hostname: "{{ ansible_fqdn }}"
lagrange_mail_dkim_selector: lagrange
lagrange_mail_relayhost: ""
lagrange_mail_deferred_age: 3600
lagrange_mail_rows: >-
  {{ lagrange_host_products | selectattr('mail_domain', 'defined') | list
  if lagrange_host_products | selectattr('mail_domain', 'defined') | list
  else ([{'name': lagrange_product, 'mail_domain': lagrange_mail_domain}] if lagrange_mail_domain else []) }}
```

A product alone sets `lagrange_mail_domain`; a host with several rows
sets `mail_domain` on each row that sends.

Alternative considered: a role in the `products` set, run per product.
Rejected: Postfix and OpenDKIM are one service per machine, and two
plays writing `main.cf` would fight.

### D2. Send-only Postfix: loopback submission, SASL, sender binding

`main.cf` sets `inet_interfaces = loopback-only`,
`mydestination =` (empty), `myhostname = {{ lagrange_mail_hostname }}`,
`relayhost = {{ lagrange_mail_relayhost }}`,
`authorized_submit_users = root`,
`smtpd_relay_restrictions = permit_sasl_authenticated, reject` and
`smtpd_sender_restrictions = reject_sender_login_mismatch`.
`master.cf` drops the `smtp inet` listener and adds
`127.0.0.1:submission inet n - n - - smtpd` with
`-o smtpd_sasl_auth_enable=yes`; the submission service is not
chrooted, so it reads the SASL database directly. Nothing listens on a
public address (`deployment/FR-364/S2`). TLS on the loopback leg is
off; outbound delivery uses `smtp_tls_security_level = may`.

SASL is Cyrus auxprop over `sasldb2` (`/etc/postfix/sasl/smtpd.conf`:
`pwcheck_method: auxprop`, `auxprop_plugin: sasldb`,
`mech_list: PLAIN LOGIN`), group `postfix`, mode 0640. Each row gets
the login `<name>@<lagrange_mail_hostname>`. Its password is generated
on the host into `<row secrets dir>/LAGRANGE_MAIL_RELAY_PASSWORD` by a
command with `creates:`, so a second converge keeps it; `saslpasswd2`
runs only when that file was just created or `sasldblistusers2` lacks
the login (`changed=0` on the second converge, `deployment/FR-364/S1`).

`smtpd_sender_login_maps = pcre:/etc/postfix/sender_logins`, one line
per row: `/@<escaped domain>$/ <login>`. A login sending from another
row's domain, or a sender with no login, is refused before the queue.

Alternative considered: Dovecot SASL. Rejected: a whole IMAP server for
an authentication socket, against a send-only relay.

### D3. OpenDKIM: one key per domain, kept in the row's secrets directory

For each row the role runs `opendkim-genkey -b 2048 -s <selector> -d
<domain>` into the row's secrets directory with `creates:` on
`dkim-<selector>.private`, so the escrow carries it and a second
converge keeps the bytes. It copies the private key to
`/etc/opendkim/keys/<domain>/<selector>.private` (owner `opendkim`,
0600) and the public `.txt` beside it (0644). `KeyTable`,
`SigningTable` (`*@<domain> <selector>._domainkey.<domain>`) and
`TrustedHosts` (`127.0.0.1`) are rendered; OpenDKIM listens on
`inet:8891@127.0.0.1` and Postfix uses it as `smtpd_milters` and
`non_smtpd_milters`, `milter_default_action = tempfail`, so a stopped
signer defers mail instead of sending it unsigned. No task prints a
key (`no_log` on every task that reads one).

### D4. The release environment gets the login

The platform role's `release_env.yml` reads
`lagrange_mail_env_secrets` beside the two existing lists, defaulting
to `['LAGRANGE_MAIL_RELAY_PASSWORD']` when the product's row is in
`lagrange_mail_rows` and `[]` otherwise, and writes
`LAGRANGE_MAIL_RELAY_USERNAME=<login>`, `LAGRANGE_MAIL_RELAY_HOST=127.0.0.1`
and `LAGRANGE_MAIL_RELAY_PORT=587` as variables. A product without a
row in the list gets none of them (`deployment/FR-364/S4`).

Alternative considered: telling each product to add the name to
`lagrange_env_extra_secrets`. Rejected: a product's own override of
that list would drop it silently.

### D5. Alerting: two units and the deferred queue

`lagrange_alert_watched_units` gains `postfix.service` and
`opendkim.service` when `lagrange_mail` is true. The alert script gains
one check, run with the minute check: `postqueue -j`, keeping entries
in the `deferred` queue whose `arrival_time` is older than
`lagrange_mail_deferred_age`, grouped by the domain of each recipient;
it raises `mail-deferred` with `<domain>: <count>` lines and never the
local part, and resolves when no entry passes the age. The Molecule
scenario lowers `lagrange_mail_deferred_age` to make the hour pass and
reads the rendered default (`deployment/FR-364/S3`).

### D6. `mix host.mail_records`: print, then check, change nothing

The task loads the inventory as `mix host.converge` does, takes each
row of `lagrange_mail_rows`, the host's addresses (`ansible_host` and
`lagrange_host_addresses` when set) and `lagrange_mail_hostname`, and
reads each domain's public key over ssh from
`/etc/opendkim/keys/<domain>/<selector>.txt`, never the `.private`
file. It prints:

- SPF: the mechanism `ip4:<addr>` or `ip6:<addr>` per address, to add
  to the domain's `v=spf1` record;
- DKIM: `<selector>._domainkey.<domain> TXT "v=DKIM1; k=rsa; p=..."`;
- DMARC: `_dmarc.<domain> TXT "v=DMARC1; p=none"` when DNS has none;
- PTR: each address should resolve to `lagrange_mail_hostname`, and
  that name back to the address.

The check uses a resolver behind a behaviour, `:inet_res` by default
and a map in tests. SPF passes when a `v=spf1` TXT holds each
mechanism; DKIM when the `p=` value, with quotes and spaces removed,
equals the host's; DMARC when any `v=DMARC1` record exists; PTR when
forward and reverse agree. Each failure is one line naming the record;
the task exits 1 when any fails (`deployment/FR-365/S2`).

### D7. `Lagrange.Mailer.Relay` over `Swoosh.Adapters.SMTP`

The adapter calls `Swoosh.Adapters.SMTP.deliver/2` with `relay`,
`port`, `username`, `password`, `auth: :always`, `tls: :never`,
`ssl: false`, `no_mx_lookups: true`, `retries: 0`, so the outbox, not
gen_smtp, owns retries. It maps gen_smtp's answers:

| gen_smtp answer | verdict |
| --- | --- |
| `{:ok, _}` | `{:ok, %{}}` |
| `{:permanent_failure, _, "5xx ..."}` under any `:send`, `:no_more_hosts` or `:retries_exceeded` | `{:error, {:refused, code, text}}` |
| `{:temporary_failure, _, "4xx ..."}` | `{:error, {:unreachable, {:temporary, code, text}}}` |
| `{:network_failure, _, _}`, `:econnrefused`, a timeout | `{:error, {:unreachable, reason}}` |

Every reason goes through a `redact/1` that replaces the configured
password and its base64 forms with `[redacted]` before it is returned
or logged. The config rows join `config_keys/0` under
`{:lagrange_kernel, Lagrange.Mailer.Relay, [...]}`:
`host` (`LAGRANGE_MAIL_RELAY_HOST`, default `127.0.0.1`), `port`
(`LAGRANGE_MAIL_RELAY_PORT`, default 587), `username` and `password`.
`mailer/1` gains a clause: the Relay adapter with no password is the
problem `"LAGRANGE_MAIL_RELAY_PASSWORD is unset; Lagrange.Mailer.Relay
cannot send mail"`, an error in `:prod` (`accounts/FR-085/S4`).
`gen_smtp` becomes a dependency of `lagrange_kernel`.

Tests run a `gen_smtp_server` stub on a free port whose session module
answers from a script (`accounts/FR-085/S1` to `S3`).

### Reuse record

- `Swoosh.Adapters.SMTP` and `gen_smtp`: adopted rather than writing an
  SMTP client (D7).
- `Lagrange.Mailer.UnisenderGo`'s verdict shapes and
  `Credential.redact/1`'s rule: reused for the Relay adapter's answers.
- `Lagrange.PlatformKernel.mailer/1`: extended, not duplicated.
- `release_env.yml`'s secret lists: extended by one list (D4).
- `lagrange_alert_watched_units` and the alert script's minute check:
  extended (D5).
- `LagrangeHost.load/1` and the inventory reading of `mix host.converge`:
  reused by `mix host.mail_records` (D6).
- `scan-uploads-with-an-antivirus-host-role`: a sibling host service;
  its role shape (one role gated by one host variable) is followed here.

## Risks / Trade-offs

- [A rebuilt host generates a new DKIM key before the escrow's copy is
  put back, and the published DNS record no longer verifies] ->
  `mix host.mail_records` names the DKIM record as differing; the
  usage rule says to put the secrets directory back before the first
  converge. Open question below.
- [A provider blocks outbound port 25 and mail sits deferred] -> the
  deferred alert fires within the hour naming the domain; an
  authenticated smarthost is a later change.
- [Mail is accepted and later bounces; the outbox shows it sent] ->
  accepted. The verdict means "handed to the relay"; bounces reach the
  domain's postmaster.
- [The deferred check in a host repo with tenants runs from the play
  that sets `lagrange_mail`] -> the host owner sets it; a tenant does
  not run the role and gets no mail alert.
- [`milter_default_action = tempfail` defers all mail while OpenDKIM is
  down] -> chosen over unsigned mail, which receivers would score as
  spam; the unit alert fires.

## Migration Plan

Lagrange first; nothing changes for a host that does not set
`lagrange_mail`. RESHER then sets `lagrange_mail: true`,
`lagrange_mail_domain` and `lagrange_mail_hostname` in its inventory,
converges, runs `mix host.mail_records` and has the records written,
sets `config :lagrange_kernel, Lagrange.Mailer, adapter:
Lagrange.Mailer.Relay` and deploys. Rollback: set the adapter back and
`lagrange_mail: false`; the role does not remove packages, and the
next change may add a removal task if a host needs it.

## Open Questions

- DKIM key on a rebuilt host: put back from the escrow by a person
  before the first converge (this design), or have the role read the
  escrow's copy before it generates one. Recommendation: the second, in
  a later change of the escrow, once the escrow has a restore path.
- An authenticated smarthost for hosts whose provider blocks port 25.
  Recommendation: a later change adding `lagrange_mail_relayhost_login`
  as a secret file, when a product hits it.
- Reading bounces back into the outbox. Recommendation: a later change
  reading delivery status notifications from a local mailbox.
