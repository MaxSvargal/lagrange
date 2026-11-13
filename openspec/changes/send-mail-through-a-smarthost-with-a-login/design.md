## Context

The relay change renders `relayhost = [<lagrange_mail_relayhost>]:25`
when a host names one, with no authentication, and watches the
deferred queue's age (`deployment/FR-364/S3`).

## Decisions

**D1. A login and a file.** `lagrange_mail_smarthost_login` is a plain
variable, because a username is not a secret. The password is read from
`<secrets dir>/mail-smarthost-password` so the escrow carries it
(`roles/escrow/tasks/collect.yml` collects every file in that
directory). `lagrange_mail_relayhost` takes a port: a host that sets a
login uses `[host]:587` unless it names another.

**D2. Postfix settings only for the smarthost.** `smtp_sasl_auth_enable
= yes`, `smtp_sasl_security_options = noanonymous`,
`smtp_sasl_password_maps = hash:/etc/postfix/sasl_passwd` and
`smtp_tls_security_level = encrypt` are rendered only when a login is
set; the map holds one line, `[host]:587 login:password`, written with
`no_log: true` and `postmap` run on change.

**D3. Fail before writing.** A first task asserts the file exists and is
non-empty when a login is set, and fails naming the variable and the
path. It runs before any `/etc/postfix` file changes.

**D4. The alert names the relay.** The deferred check already reads the
last reason of each deferred message; one reason matching
`SASL authentication failed` adds "smarthost login refused by <host>"
to the alert text. Alternative: a new alert. Rejected: the cause of a
stuck queue belongs in the stuck-queue alert a person already reads.

Enforcement: `deployment/FR-368/S1` to `S3` in the `mail` Molecule
scenario with a second container that runs a Postfix or `smtp-sink`
requiring `AUTH PLAIN` over STARTTLS, from
`packages/lagrange_host/test/mail_smarthost_molecule_test.exs` under
`:integration_docker`; `deployment/FR-368/S4` renders `main.cf` in
`packages/lagrange_host/test/mail_smarthost_render_test.exs`.

### Reuse record

- The `mail` scenario's second container (`smtp-sink`): reused.
- The secrets-directory convention and the escrow collection: reused.

## Risks / Trade-offs

- [Postfix keeps the password in `sasl_passwd.db`] -> root only, mode
  0600, and the file is in the escrow as a source file anyway.
- [A provider changes its password] -> the next converge rewrites the
  map; the old deferred mail retries with the new login.

## Open Questions

- None.
