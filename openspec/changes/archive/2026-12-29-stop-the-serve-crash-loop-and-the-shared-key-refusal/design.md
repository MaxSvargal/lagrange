## Context

Both faults are host shape the role writes: a unit with no guard for a
missing release, and a shared key owned by an account that uses it.

## Decisions

### D1. A condition and a start limit, not a disabled unit

`ConditionFileIsExecutable=SERVE_ROOT/current/bin/RELEASE` makes systemd skip
the start (the unit is inactive, not failed) while no release is installed;
`lagrange-serve` restarts it once it installs one. `StartLimitIntervalSec=600`
and `StartLimitBurst=5` stop a release that exits at once after five tries;
the unit is then failed and the health pass's failed-units line names it. A
restart after the limit is hit is refused until `reset-failed`, so
`lagrange-serve` runs `systemctl reset-failed` before each restart.

Alternative: disable the unit when no release is current. Rejected: the
converge enables it again, and the next install would have to enable it.

### D2. The key owner runs nothing

ssh checks only the owner's uid against its own: a key owned by another
account and readable through the group passes. So the shared keys belong to
`lagrange-keys`, a system account with `/usr/sbin/nologin` and no home, which
never runs ssh; every user of a key (the loop owner, the pool users, the
mirror owner, root's collector) reads it through the loop group or as root.

Alternatives: per-account `0600` copies. Rejected: every consumer reads a
fixed path under `/etc/lagrange`, and copies multiply the rotation work.
`0600` owned by one account. Rejected: the loop group's pushers, the mix
router and root's collector all read the same file.

## Risks / Trade-offs

- A host whose mirror owner is root keeps root out of the group change; root
  reads the key regardless.

## Forward review

### Related changes

Extends `deployment/FR-345` (the serve unit) and `deployment/FR-346` (`lagrange-serve`); narrows `deployment/FR-480` of describe-the-host-fleet-in-one-file, which names the mirror owner as the fleet key's owner.

### Options

Two-way door: unit directives and file owners the next converge rewrites.

### Load and time budget

None at run time; a crash-looping unit stops after 5 starts instead of one start every 5 seconds forever.

### Complexity

O(1) per unit and per key.

### Resource bounds

One system account with no home; no process.

### Recursion and re-entry

`lagrange-serve` clears the start limit only before its own restart; the converge leaves a failed unit failed so the alert stays.

### Failure and degraded mode

With no release the staging is down and the unit inactive, the same as before but silent in the journal; a release that crashes is a failed unit in the health pass.

### Security and tenancy

The key owner logs in to nothing and runs nothing; the keys stay `0640` with the loop group, so no account gains a read it lacked, and the mirror owner reads through the group.

### Public interface

New role variable `lagrange_loop_key_owner` (default `lagrange-keys`).

### Observability

`loop_host_unit_restart_loops_and_refused_keys`: restarts of `lagrange-console-serve.service` per hour in the journal and ssh "UNPROTECTED PRIVATE KEY FILE" lines, both expected 0.

### Second and third step

Every other group-shared secret under `/etc/lagrange` can take the same owner.
