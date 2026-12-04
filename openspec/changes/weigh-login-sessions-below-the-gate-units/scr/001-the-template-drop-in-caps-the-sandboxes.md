# SCR-001: deployment/FR-1941's template drop-in caps every user slice, the sandbox account's too

Status: accepted

Recommended: accept; write the session drop-in per login account (uid 1000 to 59999, the owner excepted) read from the host's passwd file, and none for system accounts or the template `user-.slice.d`.

<!-- Written by the orchestrator that reviewed task 1.1. -->

## Trigger

Signature: contradiction
Criterion: `deployment/FR-1941`
Iterations affected: 1 (lane/admit-by-pressure-1203, task 1.1, a531971e21)
Cost to date on this criterion: $0.00

## Current text

> The `loop_host` role SHALL write, under `lagrange_loop_session_units`
> (default `/etc/systemd/system`): `user-.slice.d/50-lagrange-session.conf`
> with `CPUWeight` from `lagrange_loop_session_cpu_weight` (default 25),
> `CPUQuota` of `lagrange_loop_session_cpus` (default 4) times 100% and
> `MemoryHigh` from `lagrange_loop_session_memory_high` (default `25%`);
> `user-<owner uid>.slice.d/50-lagrange-session.conf` that sets
> `CPUWeight=100` and empties `CPUQuota` and `MemoryHigh`; [...]

## Why the loop cannot satisfy it

The proposal's Non-Goals leave the Axonn sandbox account to its own role,
but `user-.slice.d` applies to every `user-<uid>.slice`, that account's
included. MEASURED 2026-12-03 by the orchestrator on 217, read only:
`user-996.slice` (axonn-gw, lingering) holds `user@996.service`, whose
`axonn.slice/axonn-sandbox.slice` runs the tenants' sandbox gateways
(`sandbox-*.scope`, beam). The template would give the people's sandboxes
4 cores and 25% of memory, under the sandbox role's own
`lagrange_sandboxes_high_mb` 12288, and `user-0.slice` (root) the same. A
person's sandbox would slow or be reclaimed to make room for gates.

## Fault layer

Spec

## Proposed replacement

> The `loop_host` role SHALL read the accounts of
> `lagrange_loop_session_passwd` (default `/etc/passwd`) and write, under
> `lagrange_loop_session_units` (default `/etc/systemd/system`), for each
> account whose uid is from 1000 to 59999 other than the loop owner,
> `user-<uid>.slice.d/50-lagrange-session.conf` with `CPUWeight` from
> `lagrange_loop_session_cpu_weight` (default 25), `CPUQuota` of
> `lagrange_loop_session_cpus` (default 4) times 100% and `MemoryHigh` from
> `lagrange_loop_session_memory_high` (default `25%`), and
> `user@<owner uid>.service.d/50-lagrange-cpu.conf` with `CPUWeight` from
> `lagrange_loop_manager_cpu_weight` (default 1000). It SHALL write no
> session drop-in for a system account, for the owner or for the template
> `user-.slice`, and SHALL remove a session drop-in it wrote for a uid
> that is no longer such an account. When a file changes it SHALL run
> `systemctl daemon-reload`, and a second converge SHALL change nothing. A
> value out of range SHALL fail the play before any file is written,
> naming the variable. An empty `lagrange_loop_session_cpu_weight` SHALL
> remove every file it wrote.

Scenarios: S1 with a passwd of the owner U, a person P (uid 1002) and a
system account S (uid 996): P's drop-in holds the three values, none
exists for U, S or `user-.slice`, the manager's holds 1000, the second run
changes nothing. S2 unchanged. S3: turned off, P's drop-in and the
manager's go. New S4: an account removed from the passwd file loses its
drop-in on the next converge.

## Behavior change?

**YES**

System accounts and root keep systemd's defaults; a person account made
after a converge runs uncapped until the next converge (the host check of
task 2.2 and every converge catch it).

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [x] contract.yaml (person): add the row `id: deployment/FR-1941/S4`,
  `test: packages/lagrange_host/test/loop_host_session_weight_test.exs`,
  `app: lagrange_host`
- [x] specs/deployment/spec.md (the replacement text, S1 and S3 updated,
  S4 added)
- [x] design.md (D1 rewritten: per-account drop-ins from the passwd file)
- [x] proposal.md (What Changes names per-account drop-ins)
- [x] tasks.md (1.1 reopened for the rework, its oracle and fault plans)
- [ ] the role and `loop_host_session_weight_test.exs` (task 1.1)

## Alternatives considered

- Keep the template and add an override per system account with a user
  slice. Rejected: the role would need to know every service account's uid
  before it lingers, and a new one starts capped, which harms the people
  whose sandboxes it runs; a new person uncapped until the next converge
  harms nobody.
- `ansible.builtin.getent`. Rejected for the test: it reads the test
  machine's accounts; a passwd path the test points at a fixture keeps the
  local play hermetic.

## Decision

By: orchestrator (standing permissions items 12 and 13, contained)
Date: 2026-12-03
Rationale: the approved text contradicts its own Non-Goals; on 217 the template would cap the tenants' sandboxes in user-996.slice. Per-account drop-ins cap only people, which the owner asked for.
