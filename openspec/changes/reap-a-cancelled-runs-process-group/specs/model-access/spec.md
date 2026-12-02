## MODIFIED Requirements

### Requirement: `015-FR-011` — what the bypass keeps, and what it cannot

Opening the muontrap wrapper directly MUST NOT give up orphan prevention. It does not:
that lives in the **C wrapper**, not the GenServer — stdin EOF, then SIGTERM → 500 ms →
SIGKILL. MEASURED through this exact bypass: closing the port on a running child reaps it.

⚠️ **Without a cgroup, reaping stops at the child's process group, except on Linux.** The
wrapper leads its child into a process group of its own and signals that group, so the child
and every descendant still in the group are reaped, foreground or background. MEASURED
2026-11-07 on macOS and on Linux with no cgroup: a descendant that leaves the group (`setsid`,
a daemon) survives. On Linux the wrapper is a child subreaper, so such a descendant is
reparented to it and reaped on cancellation too. On macOS, which has no equivalent, anything
relying on descendant cleanup MUST NOT assume it for a descendant that leaves the group.

#### Scenario: closing the port reaps the immediate child {#model-access/015-FR-011/S1}

- **WHEN** a delegated backend's run is cancelled while its child is running
- **THEN** the child process is gone after the port closes

#### Scenario: a descendant outside the group is asserted, not assumed away {#model-access/015-FR-011/S2}

- **WHEN** the child is `sh -c "A & B"` on a host without cgroups or a child subreaper, and
  A calls `setsid`
- **THEN** B is gone after the run is cancelled and the test records that A survives
- **AND** no code path treats descendant cleanup as guaranteed on such a host

#### Scenario: on Linux the wrapper reaps what leaves the group {#model-access/015-FR-011/S3}

- **WHEN** the child is `sh -c "A & B"` on Linux with no cgroup, and A calls `setsid`
- **THEN** both A and B are gone after the run is cancelled
