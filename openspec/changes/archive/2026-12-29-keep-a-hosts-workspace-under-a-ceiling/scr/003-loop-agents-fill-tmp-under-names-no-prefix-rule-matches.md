# SCR-003: agents fill /tmp under ad-hoc names that no prefix rule of `deployment/FR-357` matches

Status: accepted

Recommended: on a loop host, age every top-level entry of `/tmp` of any owner after 3 days (keeping the sockets and private directories other services own), in addition to the 1-day rules for `/tmp/gl-*` and `/tmp/loop-base-*`; do not export a `TMPDIR` yet.

## Trigger

Signature: contradiction
Criterion: deployment/FR-357
Iterations affected: none yet (found on dev1 after task 3.1 was committed)
Cost to date on this criterion: $0.00

## Current text

> The `loop_host` role SHALL remove the loop's and the gates' temporary
> directories older than 1 day, SHALL run each loop account's `gc` and its
> worktree age rule (`coding-loop/FR-353`) and prune its container build
> cache and unused images older than 2 days once a day

> The `loop_host` role installs `systemd-tmpfiles` rules for `/tmp/gl-*`,
> `/tmp/loop-base-*` and `~/loops/_wt/*` (age 1 day) (proposal, What Changes)

## Why the loop cannot satisfy it

MEASURED 2026-11-16 on dev1 (orchestrator): `/tmp` held 25 GB of stale
build directories and the disk reached 99% during a prepush. The names
were: `/tmp/dev2-tmp` (12G), `/tmp/dev2-<hex>`, `/tmp/dev2-build-<hex>`,
`/tmp/dev2_build_<hex>`, `/tmp/dev1-<hex>-build`, `/tmp/lag-<hex>-build`,
`/tmp/fr241`, `/tmp/<hex>_sb`. Almost none starts with `gl-` or
`loop-base-`. Agents and tools pick their own `/tmp` names, so a rule per
prefix removes only what the platform's own code creates, and the list can
never be complete. The requirement says "the loop's and the gates'
temporary directories" and the design lists two prefixes; read literally
the role passes its scenarios and the host still fills.

## Fault layer

Spec

The requirement scopes the rule by name. The gap is in the approved text
and design, not in the implementation of task 3.1, which follows it.

## Proposed replacement

Add to `deployment/FR-357`:

> The role SHALL also age the top-level entries of `/tmp` of any owner:
> an entry none of whose files was accessed or modified in the last
> `loop_host_tmp_age` (default 3 days) is removed. The rule SHALL keep
> `systemd-private-*`, `tmux-*`, `ssh-*`, `snap-private-tmp` and the
> `.X11-unix`, `.ICE-unix`, `.font-unix`, `.XIM-unix` and `.Test-unix`
> entries.

Add a scenario:

> `{#deployment/FR-357/S5}` Given the converged scenario with an
> `/tmp/dev2-build-x` directory 4 days old, an `/tmp/dev2-build-y`
> directory 1 hour old and a `/tmp/systemd-private-x` directory 4 days
> old, when the tmpfiles clean runs, then `/tmp/dev2-build-x` is gone and
> the other two stay.

Add to design D5:

> The `/tmp` rule is `d /tmp 1777 root root 3d` with `x` lines for the
> kept entries. It sorts before the distribution's `tmp.conf`, whose
> `D /tmp` line then yields to it. The rule is installed on loop hosts
> only: a host that is not a loop host keeps the distribution's no-age
> default. The 1-day rules for `/tmp/gl-*` and `/tmp/loop-base-*` stay.

## Behavior change?

**YES**

A file under `/tmp` that no process of a loop host touched for 3 days is
now removed. Today nothing removes it. A person must decide the age and
the keep list.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/deployment/spec.md
- [ ] design.md (D5)
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for deployment/FR-357

## Alternatives considered

- Export `TMPDIR=/tmp/gl-<account>` from the loop so that well-behaved
  tools land under the aged prefix. Not proposed now: the whole-`/tmp`
  rule already covers those tools, so the export adds nothing the rule
  lacks; tools that ignore `TMPDIR` (hard-coded `/tmp/...` as measured)
  are not helped; the directory must exist and be owned per account
  before each loop unit starts, and a long `TMPDIR` can break Unix socket
  paths (108 bytes). It touches the loop's unit environment, outside this
  role. It can follow as its own change if `/tmp` entries of loops still
  mix with other tools' entries.
- More prefixes (`dev1-*`, `dev2-*`, `lag-*`). Rejected: the measured
  names show the set is open-ended.
- A size threshold on `/tmp`. Rejected: tmpfiles has no size rule; it
  would need a custom sweep with the same keep list.
- A shorter age than 3 days. Rejected for now: a prepush of a large tree
  and a parked run's scratch can sit untouched for a day; 3 days matches
  `worktree_ttl_days`.

## Decision

By: person (MaxSvargal, standing permission 13)
Date: 2026-11-16
Rationale: on 2026-11-16 dev1 held 25 GB of stale /tmp under ad-hoc names and reached 99% during a prepush; prefix rules miss them. Accepted as proposed, TMPDIR export left to its own change.
