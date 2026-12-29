# SCR-001: a converge drops the keys people added to an account's authorized_keys

Status: proposed

Recommended: accept; the role writes the operator's keys in one managed block and keeps every other line, and the accounts role refuses a person's account instead of deleting its keys.

<!-- Written by lane lgkeys-1204 (owner report 2026-12-04: after a converge, keys of people on a host disappear). -->

## Trigger

Signature: contradiction
Criterion: `deployment/FR-1521/S3`, `deployment/FR-013/S2`
Iterations affected: 1 (lane/lgkeys-1204, task 3.2)
Cost to date on this criterion: $0.00

## Current text

> `deployment/FR-1521`: Its `authorized_keys` SHALL hold `lagrange_loop_operator_keys` when that list is not empty; the role SHALL refuse a private key there and commit none.

> `deployment/FR-1521/S3`: **THEN** the operator's `authorized_keys` holds that key with mode 0600, no key pair is generated, and a value holding `PRIVATE KEY` fails the converge

> `deployment/FR-013/S2`: **THEN** none has a login shell, a password hash, or an authorized key

## Why the loop cannot satisfy it

"Holds `lagrange_loop_operator_keys`" was met by writing the whole file from the inventory, so every converge removed any key a person had added to the operator's `authorized_keys`; the fleet (`deployment/FR-480`) and gate clients (`deployment/FR-454`) already keep a managed block and the lines outside it. `deployment/FR-013/S2` makes the accounts role delete `authorized_keys` of every account it manages, and nothing stops an inventory from naming a person's login account there, which locks that person out on the next converge. The code now does both (task 3.2); the text does not yet say so.

## Fault layer

Spec

The requirement text allowed the whole-file write and named no limit on which accounts lose their keys.

## Proposed replacement

> `deployment/FR-1521`: Its `authorized_keys` SHALL hold `lagrange_loop_operator_keys` in one block marked `# BEGIN lagrange_loop_operator_keys` and `# END lagrange_loop_operator_keys`, replaced in place on each converge, when that list is not empty; lines outside the block SHALL be kept, and a key of the list found outside a block on the first such converge SHALL be moved into it once. An empty list SHALL leave the file as it is. The role SHALL refuse a private key there and commit none.

> `deployment/FR-1521/S3`: **GIVEN** `lagrange_loop_operator_keys` with one public key, and an `authorized_keys` holding a key a person added **WHEN** the role converges, and converges again with another key in the list **THEN** the file holds the person's key and, in the block, only the list's current key, with mode 0600; no key pair is generated, and a value holding `PRIVATE KEY` fails the converge

> `deployment/FR-013` (added sentence): The accounts role SHALL refuse, naming the account and changing nothing, to manage an account that has a login shell and a home under `/home`, or that `lagrange_persons` names.

> `deployment/FR-013/S3`: **GIVEN** a service accounts list naming `ana`, a login account with home `/home/ana`, or `ivan`, a row of `lagrange_persons` **WHEN** the accounts role converges **THEN** it fails with `refused: NAME is a person's account` before any group, user or key changes

## Behavior change?

**YES**

A hand-added key on the loop operator now survives a converge, and a converge that names a person's account among the service accounts fails instead of removing that person's keys and shell.

## Blast radius

contained
Capabilities affected: loop-host, host-hardening

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/loop-host/spec.md (this change), specs/host-hardening/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [x] tests for `deployment/FR-1521/S3`, `deployment/FR-013/S2`

## Alternatives considered

The accounts role skipping a person's account with a warning instead of failing: rejected, since an inventory that lists a person as a service account is a mistake the operator must see, and a skipped account leaves the service the row meant unprovisioned. Keeping the whole-file write and listing every person's key in the inventory: rejected, since a key a person adds on the host would still vanish.

## Decision

<!-- Left empty until the person decides. `mix gatehouse.needs_person
     --accept <this file>` sets `Status: accepted` and fills the lines;
     otherwise set `Status:` to accepted, rejected or superseded and fill
     them, with `Superseded-by: <SCR path or change>` for superseded. -->

By:
Date:
Rationale:
