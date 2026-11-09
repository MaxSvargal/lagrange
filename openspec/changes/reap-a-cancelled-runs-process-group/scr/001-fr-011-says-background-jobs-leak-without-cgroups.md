# SCR-001: 015-FR-011 says a shell's background jobs leak without cgroups, and they no longer do

Status: accepted

Recommended: restate the limit as a descendant that leaves the child's process group, and make S2 record that case.

## Trigger

Signature: contradiction
Criterion: model-access/015-FR-011, model-access/015-FR-011/S2
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> ⚠️ **Descendant reaping requires cgroups, and macOS has none.** MEASURED on macOS: the
> immediate child is always reaped, but `sh -c "A & B"` leaks **both**. This is a stated
> limit of the host, not a defect to be fixed here, and anything relying on descendant
> cleanup MUST NOT assume it on macOS.

> - **WHEN** the child is `sh -c "A & B"` on a host without cgroups
> - **THEN** the test records that descendants survive
> - **AND** no code path treats descendant cleanup as guaranteed on such a host

## Why the loop cannot satisfy it

The vendored muontrap now signals its child's process group, so on a host without cgroups `sh -c "A & B"` is reaped, A and B included. MEASURED 2026-11-07 on macOS 26 and on Ubuntu 24.04 with no cgroup: both sleeps are gone after `GenServer.stop`. S2's THEN can no longer be met by that child, and the test that recorded the leak was written to fail the day it stopped leaking, which it did. What still survives is a descendant that calls `setsid` or otherwise leaves the group. The text also blames macOS alone, while the Ubuntu dev server without a delegated cgroup had the same gap, wider before this change: dash forks the last command of `sh -c`, so even a shell's foreground child survived.

## Fault layer

Spec

The requirement records a measurement of the old wrapper as a property of the host. The code is right to reap more; the text describes a limit that moved.

## Proposed replacement

> ⚠️ **Without a cgroup, reaping stops at the child's process group.** The wrapper leads
> its child into a process group of its own and signals that group, so the child and every
> descendant still in the group are reaped, foreground or background. MEASURED 2026-11-07
> on macOS and on Linux with no cgroup: a descendant that leaves the group (`setsid`, a
> daemon) survives. Anything relying on descendant cleanup MUST NOT assume it for such a
> descendant on a host without cgroups.

> #### Scenario: a descendant outside the group is asserted, not assumed away
>
> - **WHEN** the child is `sh -c "A & B"` on a host without cgroups, and A calls `setsid`
> - **THEN** B is gone after the run is cancelled and the test records that A survives
> - **AND** no code path treats descendant cleanup as guaranteed on such a host

## Behavior change?

**YES**

Cancellation now ends a shell's foreground and background children on every host, where before it ended only the immediate child without a cgroup. A person decides whether the requirement promises that.

## Blast radius

contained
Capabilities affected: model-access

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/model-access/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for model-access/015-FR-011/S1, model-access/015-FR-011/S2

## Alternatives considered

- Keep the text and revert the group signal, recording the Linux foreground leak as a second measured limit. Rejected: every cancelled narrowed-egress run on Linux left its `socat` bridge running, and on macOS, where `sandbox-exec` adds no PID namespace, a delegated CLI's backgrounded tool subprocesses outlived a cancel (R18).
- Restate the limit for Linux alone with `PR_SET_CHILD_SUBREAPER`, which reaps even a `setsid` descendant. Rejected for now: macOS has no equivalent, and the group signal closes the measured gap on both.

## Decision

By: person
Date: 2026-11-08
Rationale: as recommended
