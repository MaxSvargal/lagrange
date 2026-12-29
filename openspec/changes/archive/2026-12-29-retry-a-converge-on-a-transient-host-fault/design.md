## Context

`mix host.converge` ran `ansible-playbook` once and turned any non-zero exit into one
`fail converge` row; the pin's source was never asked whether it holds the pinned commit.
This change adds a pin preflight (`deployment/FR-9342`) and a bounded rerun of a play a
transient host fault stopped (`deployment/FR-9343`).

## Decisions

- The preflight asks a local path with `git cat-file -e SHA^{commit}`, a URL with
  `git ls-remote`; a pinned commit that no listed ref names (an older pin) is fetched with
  `--depth=1` into `_build/lagrange/preflight.git`, so a pin behind the source's tips is not
  refused by mistake. Only a source that answers and lacks the commit fails; one that does not
  answer warns, as the `PIN-LAG` row of `deployment/FR-1601` does.
- The play's output streams to the person through `LagrangeHost.Tee`, which keeps its last
  256 KiB for the fault match, so a long play still prints live.
- Exit 4 is a fault by itself; exit 2 is one only with `Connection reset by peer` or
  `Timeout (Ns) waiting for privilege escalation prompt` in the output. Three runs at most.
- `ANSIBLE_SSH_RETRIES=3` and `ANSIBLE_TIMEOUT=30` go into the play's environment unless the
  caller's environment sets them.

## Forward review

### Related changes

- `keep-each-hosts-platform-pin-at-main` owns the `PIN-LAG` row and `--follow-main`; this
  change adds a separate `pin-source` row and does not touch `LagrangeHost.Source.lag/1`.

### Options

Two-way door: both rows are additive; dropping the retry restores one run per converge.

### Load and time budget

The preflight is one `git ls-remote` (and at most one shallow fetch) per converge, seconds
against a play of minutes. A retry costs one more play, at most two.

### Complexity

O(1) per converge: one preflight, at most three plays.

### Resource bounds

The tee keeps at most 256 KiB of output; the scratch repository holds one shallow commit per
pin.

### Recursion and re-entry

A rerun is the same play; Ansible's tasks are idempotent, so a play rerun after a fault
converges the same host.

### Failure and degraded mode

A source that does not answer gives a `warn pin-source` row and the converge goes on. A third
faulted run fails with the fault named.

### Security and tenancy

n/a: reads the pin's source with the person's own git credentials; no new secret.

### Public interface

New report rows `pin-source` and `retry`; a new `fail converge` detail naming the runs and
the fault. No new flag.

### Observability

Each rerun prints a `retry` row with the run, the exit status and the fault.

### Second and third step

n/a: none planned.
