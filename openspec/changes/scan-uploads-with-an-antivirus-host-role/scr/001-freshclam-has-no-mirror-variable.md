# SCR-001: a host that cannot reach the default ClamAV mirrors cannot update its signatures

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

Recommended: add `lagrange_clamav_mirror` to the role, defaulting to the upstream database mirror, and one scenario that holds it.

## Trigger

Signature: contradiction
Criterion: `deployment/FR-299`
Iterations affected: 0 (found by the drafting lane of `let-a-product-set-its-backup-retention-and-drill`)
Cost to date on this criterion: $0.00

## Current text

> A host that declares the antivirus role SHALL run clamd and its
> signature updater as services that start at boot [...] The host's
> alerting SHALL fire when clamd does not answer a `PING` or its
> signatures are older than three days [...]

Design D4 installs `clamav-freshclam` from the distribution and writes
`clamd.conf`. It writes no `freshclam.conf` line, so the updater uses
the distribution's mirror, `database.clamav.net`.

## Why the loop cannot satisfy it

The text asks for signatures no older than three days and for an alert
when they are, yet gives a host no way to point the updater at a mirror
it can reach. A product whose host sits behind a provider or a firewall
that blocks `database.clamav.net` (or whose organisation runs an
internal mirror) converges the role, sees clamd answer, and then gets
the "signatures older than three days" alert on day four with nothing a
person can set to clear it except editing the distribution's file,
which the next converge rewrites. The requirement and the alert cannot
both hold on such a host.

## Fault layer

Spec - the role has a setting the text omits; the code and the tasks
follow the text as written.

## Proposed replacement

> `deployment/FR-299`, one sentence added after the one that ends "[...]
> the host's memory budget counts.":
>
> The updater SHALL fetch signatures from the mirror the host's
> `lagrange_clamav_mirror` names, and from `database.clamav.net` when the
> host does not set it.
>
> One scenario added:
>
> #### Scenario: a host names its own mirror {#deployment/FR-299/S4}
> - **GIVEN** a host whose vars set `lagrange_clamav_mirror: mirror.example.test`
> - **WHEN** the role is converged twice
> - **THEN** `freshclam.conf` holds `DatabaseMirror mirror.example.test` and no other `DatabaseMirror` line, a host that sets nothing holds `DatabaseMirror database.clamav.net`, and the second converge reports `changed=0`
>
> Design D4, one sentence: `lagrange_clamav_mirror` (default
> `database.clamav.net`) renders the one `DatabaseMirror` line of
> `freshclam.conf`.
>
> Task 2.1 gains the variable, the template line and S4 in the same
> Molecule test. Oracle: a template that keeps the distribution's
> `DatabaseMirror` line beside the new one leaves two lines and fails S4's
> "no other line" check.

## Behavior change?

**YES**

A host gains a setting it did not have. A host that sets nothing renders
the mirror the distribution already uses, so no existing host changes.
A person decides because it adds a role variable and a scenario to an
approved requirement.

## Blast radius

contained
Capabilities affected: `deployment`

## Downstream regeneration required

- [ ] contract.yaml (one scenario, `deployment/FR-299/S4`, same test file)
- [x] specs/deployment/spec.md
- [x] tasks.md (task 2.1 gains the variable and S4)
- [ ] tests for `deployment/FR-299/S4`

## Alternatives considered

A follow-up draft change that adds the variable. Rejected: the role is
not yet built, so the variable is one template line in a task that has
not started, and a second change on the same role would edit
`FR-299` again and need an order against this one. It would fit if the
role had already landed.

A proxy setting (`HTTPProxyServer`) instead of a mirror. Rejected for
this SCR: a blocked host usually has an internal mirror or a provider
mirror, a proxy is a different network shape, and it can be added later
through the same file without changing this variable.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept as recommended; the antivirus role is not built on main (task 2.1 open, no clamav role under lagrange_host), so FR-299 gains the mirror sentence and S4, the contract its S4 row, design D4 the variable and task 2.1 the template line, S4 and the oracle.
