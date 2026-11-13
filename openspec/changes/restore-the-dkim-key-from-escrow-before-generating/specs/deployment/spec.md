## ADDED Requirements

### Requirement: `deployment/FR-367` - a rebuilt host takes its DKIM key from the escrow before it makes one

When the `mail` role finds no DKIM key for a row in the host's secrets
directory and the host's escrow file holds one under the same name, the
converge SHALL write that key into the secrets directory before any key
is generated, and SHALL generate none for that row. When the escrow file
holds the key and it cannot be decrypted, the converge SHALL stop before
it writes a mail file, naming the row and the escrow file, and SHALL NOT
generate a key. When neither holds one, the role SHALL generate a key as
`deployment/FR-364` says. No key SHALL appear in output, a log or a
task result.

#### Scenario: a rebuilt host gets the key it had {#deployment/FR-367/S1}
- **GIVEN** an escrow file that holds `dkim-mail.private` for `demo.test`, and a host with an empty secrets directory
- **WHEN** the `mail` role is converged
- **THEN** the host's key equals the escrow's, no `opendkim-genkey` ran, and `mix host.mail_records` reports the published DKIM record as matching

#### Scenario: the escrow cannot be read {#deployment/FR-367/S2}
- **GIVEN** the same escrow, and a control node without the private key
- **WHEN** the role is converged
- **THEN** the converge fails naming `demo.test` and the escrow file, no key exists in the secrets directory, and no `/etc/opendkim` file was written

#### Scenario: a first converge generates {#deployment/FR-367/S3}
- **GIVEN** a host whose escrow file holds no DKIM key
- **WHEN** the role is converged
- **THEN** a key is generated once, and the second converge reports `changed=0`

#### Scenario: the key is never printed {#deployment/FR-367/S4}
- **GIVEN** the restore step rendered for a row
- **WHEN** its tasks are read
- **THEN** every task that reads or writes a key sets `no_log`, and no task registers the decrypted value without it
