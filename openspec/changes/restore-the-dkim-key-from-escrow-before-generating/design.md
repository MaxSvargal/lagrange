## Context

The escrow role writes `ops/secrets/platform.sops.yaml` after each
converge: a sops file whose `secrets` map holds the secrets directory's
files by basename, so a key the mail role generates as
`dkim-<selector>.private` is in it from the second converge on
(`roles/escrow/tasks/collect.yml`, `main.yml`). Encryption needs only
the recipients' public keys; decryption needs a private key on the
control node, which a rebuild by the owner has.

## Decisions

**D1. The escrow side owns the read.** `roles/escrow/tasks/restore.yml`
takes `lagrange_escrow_restore_names` and, for each name missing from the
secrets directory, runs `sops --decrypt --extract '["secrets"]["<name>"]'`
on the control node (`delegate_to: localhost`, `no_log: true`), and
copies the value to the host with mode 0600 root. The mail role includes
it with the names `dkim-<selector>.private` for its rows. Alternative:
the mail role calls sops itself. Rejected: the escrow role owns the file
format, the recipients and the rule that no plaintext reaches a result.

**D2. Fail closed.** If the escrow file holds the name and decryption
fails, the step fails with a message naming the row and the file; the
mail role does not reach `opendkim-genkey`. If the escrow file does not
hold the name, the step does nothing. The check "does the file hold the
name" reads the file's keys, which sops leaves in clear.

**D3. One decrypt per missing key.** `--extract` returns one value, and
nothing else of the escrow is read.

Enforcement: `deployment/FR-367/S1` to `S3` in the `mail` Molecule
scenario, run from `packages/lagrange_host/test/mail_escrow_restore_molecule_test.exs`
under `:integration_docker`, with a test sops key in the scenario's
`prepare.yml`; `deployment/FR-367/S4` renders the step in
`packages/lagrange_host/test/escrow_restore_render_test.exs`.

### Reuse record

- `roles/escrow/tasks/collect.yml`: the file format it writes is the one
  read back.
- The sops test key pattern of the existing `escrow` scenario: reused.

## Risks / Trade-offs

- [A person without the private key rebuilds the host] -> D2 stops the
  converge instead of minting a key; the message names the file, so the
  person can fetch the key or delete the escrow entry on purpose.
- [The first converge on a new host has no escrow entry] -> the role
  generates, and the escrow carries the key from the next converge.

## Open Questions

- None. The order against `send-mail-through-a-host-mail-relay` is
  `depends_on`.
