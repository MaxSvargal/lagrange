## ADDED Requirements

### Requirement: `deployment/FR-368` - the mail relay can log in to a smarthost

A host whose vars set `lagrange_mail_smarthost_login` SHALL send every
outgoing message through `lagrange_mail_relayhost` over an encrypted
connection with that login, taking the password from the host's secrets
directory file `mail-smarthost-password`; a host that sets no login
SHALL render the relay as `deployment/FR-364` says. A login set with no
password file SHALL stop the converge before any mail file is written,
naming the variable and the path. The password SHALL appear in no log,
result or alert. The deferred-mail alert SHALL name the relay host and
say the login was refused when a deferred message's last reason is an
authentication failure, and SHALL NOT name the login.

#### Scenario: mail leaves through the smarthost with the login {#deployment/FR-368/S1}
- **GIVEN** a host with a login and password file, and a smarthost stub that requires `AUTH PLAIN` over STARTTLS
- **WHEN** a product sends a message through the relay
- **THEN** the stub received it once, authenticated as the configured login, and the second converge reports `changed=0`

#### Scenario: a login without a password stops the converge {#deployment/FR-368/S2}
- **GIVEN** a host with `lagrange_mail_smarthost_login` and no password file
- **WHEN** the role is converged
- **THEN** the converge fails naming the variable and the path, and no file under `/etc/postfix` changed

#### Scenario: a refused login is named {#deployment/FR-368/S3}
- **GIVEN** a smarthost stub that refuses the login
- **WHEN** a message defers for more than an hour and the alerting check runs
- **THEN** the alert names the relay host and says the login was refused, holds no login and no password, and resolves once the stub accepts

#### Scenario: no login, no change {#deployment/FR-368/S4}
- **GIVEN** a host that sets no login
- **WHEN** `main.cf` is rendered
- **THEN** it holds no `smtp_sasl` line and no `smtp_tls_security_level` line, and equals the file `deployment/FR-364` renders
