## ADDED Requirements

### Requirement: `deployment/FR-369` - the relay delivers bounces to a mailbox the product reads

A host whose vars set `lagrange_mail: true` and whose product row sets
`bounce_mailbox` SHALL deliver mail addressed to `bounces@<mail_domain>`
to a Maildir under the product's state directory, owned by the product's
account with no access for any other account, and SHALL deliver mail for
no other local address. Mail the relay sends for that product SHALL
carry that address as its envelope sender. A product row without
`bounce_mailbox` SHALL render what `deployment/FR-364` renders. A second
converge SHALL report no change.

#### Scenario: a bounce reaches the mailbox {#deployment/FR-369/S1}
- **GIVEN** a host with the role, a row with `bounce_mailbox` and a relay stub that refuses a recipient after accepting the message
- **WHEN** the product sends a message and the stub returns a notification
- **THEN** a file exists in the row's Maildir, the sender of the sent message was `bounces@<mail_domain>`, and no other account can read the directory

#### Scenario: a row without the key {#deployment/FR-369/S2}
- **GIVEN** a row without `bounce_mailbox`
- **WHEN** Postfix's `main.cf` is rendered and the role is converged twice
- **THEN** it equals what `deployment/FR-364` renders, no Maildir exists, and the second converge reports `changed=0`
