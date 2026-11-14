## Why

A message the relay of `send-mail-through-a-host-mail-relay` accepted
is handed on; if the recipient's server later refuses it, Postfix
sends a delivery status notification (DSN) to the envelope sender, and
nobody reads it. The platform's outbox shows the message as sent, so a
member who mistyped an address, or whose mailbox is full, waits for a
sign-in link that will never arrive and the product has no way to say
so. That change's Non-Goals leave this for a later change.

## What Changes

- The host's relay uses one envelope-sender address per product,
  `bounces@<mail_domain>`, delivered to a local mailbox the host owns
  (a Maildir under the product's state directory), and nothing else
  reads it.
- `lagrange_kernel` reads that mailbox: a job parses each DSN, matches it
  to the outbox row by the message id the adapter set, and marks the row
  bounced with the reply code and text. A permanent failure (5.x.x)
  marks it bounced and stops retries; a delayed notice (4.x.x) is
  recorded and changes nothing.
- A member-facing surface that already shows the outbox verdict shows
  "bounced" with the plain reason, so a product can tell the person to
  correct the address.
- The reply text is redacted through the platform's redaction before
  it is stored; the recipient's address is not logged.

## Non-Goals

- Reading any other mail from the mailbox; a message that is not a DSN
  is left in place and counted.
- Retrying a bounced message; the verdict is final.
- Feedback-loop (spam complaint) reports.
- Receiving mail from outside: the mailbox is filled by the local
  Postfix alone, and nothing listens.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `accounts`: adds `accounts/FR-086`, a bounce marks the outbox row.
- `deployment`: adds `deployment/FR-369`, the relay's bounce mailbox.

## Impact

- `lagrange_host`: `roles/mail` (a local delivery for the bounce
  address, the Maildir, its permissions), the `mail` Molecule scenario,
  `usage-rules/hosts.md`.
- `lagrange_kernel`: a bounce reader job, a DSN parser, an outbox
  action and its verdict, config rows in
  `Lagrange.PlatformKernel.config_keys/0`.

## Consumers

- RESHER: `lib/resher/mailer.ex` and its sign-in and password-reset
  mail; it reads the outbox verdict to word the screen.
- Axonn: sends through UnisenderGo, which reports its own bounces; it
  sets no mailbox and is unchanged.

Cost: one local delivery, one reader job of about two hundred lines, one
outbox verdict.
Escape hatch: set no bounce mailbox; the adapter sends as before and no
job runs.
