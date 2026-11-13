## ADDED Requirements

### Requirement: `deployment/FR-364` - a host that sends mail runs a send-only relay that signs each product's mail

A host whose vars set `lagrange_mail: true` SHALL run Postfix and
OpenDKIM as services that start at boot. Postfix SHALL accept mail
only on a loopback submission port, only after a login, and SHALL
accept from a product's login only a sender in that product's
`mail_domain`; it SHALL accept no mail from outside the host and SHALL
not relay for a local account without a login. Each product row with a
`mail_domain` SHALL have its own login, whose password the converge
generates once into the host's secrets directory and writes into that
product's release environment, and its own DKIM key, generated once on
the host into the secrets directory and never printed. Every message
from a product's domain SHALL leave with a DKIM signature of that
domain. The host's alerting SHALL fire when Postfix or OpenDKIM is not
running, or when a deferred message is older than one hour, naming the
service or the recipient domain and the count, and never an address;
it SHALL resolve when the cause is gone. A second converge SHALL
report no change and SHALL keep each key and password. A host that
does not set `lagrange_mail` SHALL get none of it.

#### Scenario: a product sends signed mail {#deployment/FR-364/S1}
- **GIVEN** a host with `lagrange_mail: true`, a row `demo` with `mail_domain: demo.test`, and a relay host that captures what it receives
- **WHEN** it is converged twice, and a message from `noreply@demo.test` is submitted on the loopback port with `demo`'s login from the release environment
- **THEN** the captured message carries a `DKIM-Signature` with `d=demo.test` that verifies against the public key the role wrote, the second converge reports `changed=0`, and the key and the password hold the bytes the first converge wrote

#### Scenario: a product cannot send as another or without a login {#deployment/FR-364/S2}
- **GIVEN** the host of S1 with a second row `shop` and `mail_domain: shop.test`
- **WHEN** `shop`'s login submits a message from `noreply@demo.test`, a local account submits one with no login, and a connection to ports 25 and 587 is attempted on the host's public address
- **THEN** both submissions are refused and nothing is queued, and both connections are refused

#### Scenario: the relay stops or mail is stuck {#deployment/FR-364/S3}
- **GIVEN** a converged host with the role
- **WHEN** Postfix is stopped and the alerting check runs, then Postfix starts with a message to an unreachable domain deferred for more than an hour and the check runs again
- **THEN** the first alert names Postfix, the second names the recipient domain and the count and holds no address, and both resolve once Postfix runs and the queue is empty

#### Scenario: a host without the role {#deployment/FR-364/S4}
- **GIVEN** a host whose vars do not set `lagrange_mail`
- **WHEN** it is converged
- **THEN** no Postfix or OpenDKIM package, unit, key or alert check exists on it, and no release environment holds a relay login

### Requirement: `deployment/FR-365` - `mix host.mail_records` prints and checks the DNS records each mail domain needs

`mix host.mail_records` SHALL print, for each product row with a
`mail_domain` on the host the inventory names, the SPF mechanism that
admits the host's addresses, the DKIM TXT record at
`<selector>._domainkey.<domain>` holding the public key the host holds,
a starting DMARC record for a domain that has none, and the reverse
name the host's addresses need, which SHALL equal the relay's host
name. It SHALL then look each record up in DNS and name each one that
is missing or differs, exiting non-zero when any does and zero when
none does. It SHALL change nothing on the host or in DNS and SHALL
print no private key.

#### Scenario: the records a domain needs {#deployment/FR-365/S1}
- **GIVEN** a host with the role, a row `demo` with `mail_domain: demo.test`, and an address `203.0.113.7`
- **WHEN** `mix host.mail_records` runs
- **THEN** it prints `ip4:203.0.113.7` for `demo.test`'s SPF, a `lagrange._domainkey.demo.test` TXT record holding the host's public key, `v=DMARC1; p=none` for `_dmarc.demo.test`, and the reverse name for `203.0.113.7`, and its output holds no `PRIVATE KEY`

#### Scenario: DNS that does not match {#deployment/FR-365/S2}
- **GIVEN** DNS whose SPF for `demo.test` lacks the host's address and whose DKIM record holds another key
- **WHEN** `mix host.mail_records` runs
- **THEN** it names the SPF record and the DKIM record as differing and exits 1, and once DNS holds both it exits 0
