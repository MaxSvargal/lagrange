# SCR-001: coding-loop/FR-366 promises the steward "its own key", and D3 and the role give it none

Status: accepted

Recommended: accept; reword the requirement to "no key to any production host", which is what design D3 and the role already do.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-366`
Iterations affected: 0 (found while giving the steward its own checkout, 2026-11-16)
Cost to date on this criterion: $0.00

## Current text

> The steward SHALL run as its own host account with its own key, hold no
> production credential, and mark each commit and decision row it makes with
> `Acted-By: steward`.

## Why the loop cannot satisfy it

The same change says the opposite in two places. Design D3 gives the account
"no key to any production host" and tests it by "if the steward were fully
compromised it could reach staging and the mirror's main through gated
verbs, not production". The role builds the account with
`generate_ssh_key: false` (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward.yml:23`),
and `coding-loop/FR-366/S2` grades that no key file names a production host.
A task that makes "its own key" true would add a key the design says must not
exist, and `FR-366/S2` would then have a key file to grade against. The
steward reaches the mirror and staging by the loop group and sudoers lines,
not by a key of its own.

## Fault layer

Spec

The requirement says "its own key" where the design means "its own account".

## Proposed replacement

> The steward SHALL run as its own host account, in the loop group, that
> holds no key to any production host and no other production credential,
> and SHALL mark each commit and decision row it makes with
> `Acted-By: steward`.

`proposal.md` line "It runs as its own host account with its own key" is
reworded the same way. No scenario changes: `coding-loop/FR-366/S1` and
`S2` grade the author check and the absence of a production key, which this
text states.

## Behavior change?

**NO**

The role generates no key today (`steward.yml:23`), `FR-366/S2` already
fails a key file that names a production host, and no task adds a key. The
new wording describes what the host does; the old wording described a key
that does not exist.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml (no change: no scenario id moves)
- [x] specs/coding-loop/spec.md (`coding-loop/FR-366`)
- [x] proposal.md (the identity bullet)
- [ ] tasks.md (no change)
- [ ] tests for `coding-loop/FR-366/S1` and `S2` (no change)

## Alternatives considered

- Give the account a key of its own, limited to the mirror: rejected, the
  mirror push already goes through the land command's compare-and-swap as
  the loop group, so the key would add a credential and no reach.
- Leave the sentence and read "key" loosely: rejected, a requirement a
  reviewer must reinterpret is the gap this note closes.

## Decision

By: person (owner)
Date: 2026-11-16
Rationale: the role already sets generate_ssh_key: false and D3 gives the steward no production key; FR-366 is reworded to say no key to any production host. Behaviour does not change.
