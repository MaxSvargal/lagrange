## Why

A hosting provider often blocks outbound port 25, and the relay of
`send-mail-through-a-host-mail-relay` then holds every message deferred.
That change lets a host name an unauthenticated `lagrange_mail_relayhost`
and records a login for it as a later change. A provider's smarthost
(a transactional mail service on port 587) needs a login; without it a
product on such a host cannot send account mail from its own machine.

## What Changes

- A host variable `lagrange_mail_smarthost_login` names the login of the
  smarthost; its password is a file in the host's secrets directory,
  `mail-smarthost-password`, which the escrow carries.
- The `mail` role writes Postfix's `smtp_sasl_password_maps`
  (`/etc/postfix/sasl_passwd` and its `.db`, owner root, mode 0600),
  turns on `smtp_sasl_auth_enable` and `smtp_tls_security_level =
  encrypt` for that relay only, and keeps both off when no login is set.
- A login set with no password file stops the converge before any mail
  file is written, naming the variable and the path. A password
  appears in no log, task result or alert.
- The deferred-mail alert of `deployment/FR-364` also fires on an
  authentication failure to the smarthost (`SASL authentication failed`
  in the queue's last reason), naming the relay host and no login.

## Non-Goals

- A provider's HTTP API; the smarthost is SMTP only.
- Several smarthosts or a smarthost per product domain.
- Creating the smarthost account or its password; a person does.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-368`, the mail relay's smarthost
  login.

## Impact

- `lagrange_host`: `roles/mail` (defaults, `main.cf` template, a
  password task, the alert check), the `mail` Molecule scenario,
  `usage-rules/hosts.md`.

## Consumers

- RESHER: `lib/resher/mailer.ex` sends through the relay; its provider
  blocks port 25, so it sets `lagrange_mail_relayhost` and
  `lagrange_mail_smarthost_login`.
- Axonn: declares no mail role and is unchanged.

Cost: one variable, one secret file, one template block, one alert
reason.
Escape hatch: leave `lagrange_mail_smarthost_login` unset; the role
renders what `send-mail-through-a-host-mail-relay` renders.
