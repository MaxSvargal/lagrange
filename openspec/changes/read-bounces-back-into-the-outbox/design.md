## Context

The adapter's answers (`accounts/FR-085`) end at the relay's acceptance.
The outbox's mail row (`accounts/FR-009`) has the states a send can
reach; "bounced after acceptance" is not one of them. This draft names
the shape and leaves the state-machine edit to its first task, which
reads the resource before changing it.

## Decisions

**D1. A bounce address per product domain.** Postfix's
`virtual_alias_maps` send `bounces@<mail_domain>` to a `local` delivery
into `/var/lib/<product>/mail/bounces/Maildir`, owner the product's
account, mode 0700. The adapter sets the envelope sender (`MAIL FROM`) to
that address and the header `From` to the product's choice, and sets a
`Message-ID` of `<outbox id>@<mail_domain>`.

**D2. The match is the Message-ID.** A DSN holds the original headers
(RFC 3464's `message/delivery-status` and the returned message or its
headers). The parser reads `Original-Message-ID` or the returned
`Message-ID`, and the outbox id before `@`. A DSN it cannot match is left
in place and counted in a telemetry event, never dropped.

**D3. A job, not a listener.** A periodic job reads new files in the
Maildir, parses, acts, and moves each handled file to `cur/`. The period
is the product's configuration, default one minute. A permanent status
marks the row bounced through an Ash action on the outbox resource with
the status code and a redacted reply text; the state change is made with
the resource's state machine, not a field write.

**D4. Idempotent.** A second DSN for the same row does nothing; a DSN for
a row already bounced is moved to `cur/` and counted.

Enforcement: `accounts/FR-086/S1` to `S4` in
`packages/lagrange_kernel/test/lagrange/mailer/bounce_test.exs` over
fixture DSN files; `deployment/FR-369/S1` and `S2` in the `mail`
Molecule scenario from `packages/lagrange_host/test/mail_bounce_molecule_test.exs`
under `:integration_docker`.

### Reuse record

- `Lagrange.Mailer.Relay` (`accounts/FR-085`): extended with the envelope
  sender and the Message-ID.
- The outbox resource and its state machine: extended with one state.
- The platform's periodic job pattern and `Credential.redact/1`: reused.
- An Elixir DSN parser: not searched in this draft; task 1.1 checks Hex
  and installed deps before writing one.

## Risks / Trade-offs

- [A provider rewrites the Message-ID] -> a DSN that cannot be matched is
  counted; a product that sees the count rise can set the id header it
  controls end to end.
- [The Maildir fills with unmatched files] -> the count is an alert
  signal of `deployment/FR-364`'s kind; this draft does not add the
  alert, a task decides it.

## Open Questions

- The outbox state: a new `bounced` state reached from `sent`, or a flag.
  Recommendation: a state, so a product's policies and screens can read
  it. Task 1.1 reads `accounts/FR-009` and settles it.
