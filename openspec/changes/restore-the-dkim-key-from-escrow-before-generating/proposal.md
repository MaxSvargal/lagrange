## Why

`send-mail-through-a-host-mail-relay` generates each domain's DKIM key
once on the host and keeps it in the secrets directory, which the
escrow carries. On a rebuilt host the secrets directory is empty, so
the role would generate a new key; the DNS record a person published no
longer verifies and every message from the domain fails DKIM until the
record is rewritten. That change's design leaves the choice open: a
person puts the directory back by hand before the first converge, or
the role reads the escrow's copy. The decision for this change is the
second.

## What Changes

- The `escrow` role gains a restore step the `mail` role runs before it
  generates a key: when the host has no `dkim-<selector>.private` for a
  row and the host's escrow file holds one, the step decrypts that one
  value and writes it into the row's secrets directory (owner root,
  mode 0600), then the mail role finds it and generates nothing.
- When the escrow holds a key and the control node cannot decrypt it
  (no private key for the escrow's recipients), the mail role stops
  before it writes any file, naming the row and the escrow file. It does
  not generate a second key in its place.
- When neither the host nor the escrow holds a key, the role generates
  one as before.
- No key is printed, logged or placed in a task result.

## Non-Goals

- Restoring any other secret from the escrow; this change restores
  DKIM keys only, and the step takes a list of names so a later change
  can add others.
- Writing the escrow earlier than the converge does today.
- Rotating a key.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-367`, a rebuilt host takes its DKIM
  key from the escrow.

## Impact

- `lagrange_host`: `roles/escrow` (a `restore.yml` task file), `roles/mail`
  (an include before key generation), the Molecule scenarios `mail` and
  `escrow`, `usage-rules/hosts.md`.

## Consumers

- RESHER: `lib/resher/mailer.ex` sends through the relay of
  `send-mail-through-a-host-mail-relay` on a host it rebuilds from the
  repository.
- Axonn: declares no mail role and is unchanged.

Cost: one task file in the escrow role and one include in the mail
role; one `sops --decrypt --extract` per missing key.
Escape hatch: the host's secrets directory already holds the key, as on
a host that was not rebuilt; the step does nothing.
