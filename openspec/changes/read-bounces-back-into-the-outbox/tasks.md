## 1. The reader in the kernel

- [ ] 1.1 Read `accounts/FR-009` and the outbox resource, then record the state decision (a `bounced` state reached from `sent`, or a flag) in `design.md`'s Open Questions; check Hex and the installed deps for a DSN parser before writing one. Verify the design names the decision and the parser choice. {no-behavior: reading and a design edit} {tokens: 20000} {tier: standard}
- [ ] 1.2 Write `accounts/FR-086/S1` to `S4` first in `packages/lagrange_kernel/test/lagrange/mailer/bounce_test.exs` over fixture DSN files (a 5.1.1 refusal, a 4.4.1 delay, an ordinary message, an unmatched id); red while no reader exists. Then add the parser, the reader job and the outbox action through the state machine (D2, D3, D4). Verify the four scenarios and the package's mailer tests. Oracle: a reader that matches on the recipient address instead of the message id puts the address in the log and fails S1's log check; a reader that marks a 4.x.x notice bounced fails S2; one that deletes an unmatched file fails S3's unmodified check. {tokens: 80000} {tier: standard}
- [ ] 1.3 Set the envelope sender and the Message-ID in `Lagrange.Mailer.Relay` when the config row `bounce_mailbox` is present (D1); write the assertion in `accounts/FR-086/S1`'s test against the `gen_smtp_server` stub of `accounts/FR-085`. Verify it and `test/lagrange/mailer/relay_test.exs`. Oracle: an adapter that sets the header `Return-Path` and leaves `MAIL FROM` unchanged fails the stub's sender assertion. {tokens: 25000} {tier: standard}

## 2. The mailbox on the host

- [ ] 2.1 Write `deployment/FR-369/S1` and `S2` first in `packages/lagrange_host/test/mail_bounce_molecule_test.exs` under `:integration_docker`, over the `mail` scenario with a relay stub that returns a notification; red while no local delivery exists. Then add the alias, the Maildir task and its permissions to the `mail` role, gated on `bounce_mailbox` (D1). Verify both and a second converge with `changed=0`. Oracle: a Maildir with mode 0755 lets another account read it and fails S1; an alias map that accepts any local address delivers the postmaster's mail there and fails S1's other-address line. {tokens: 70000} {tier: standard}

## 3. Docs

- [ ] 3.1 Document `bounce_mailbox`, the reader's configuration and the outbox verdict in `packages/lagrange_host/usage-rules/hosts.md` and in `lagrange_kernel`'s usage rules; add both `CHANGELOG.md` entries. Verify `mix precommit`'s `package_surface` step passes. {no-behavior: documentation} {tokens: 10000} {tier: standard}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate read-bounces-back-into-the-outbox --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000} {tier: standard}
