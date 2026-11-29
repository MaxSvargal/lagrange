## Context

`deployment/FR-443` holds the loop host's `main` at the forward URL
while green names another commit (`post-receive.j2:31-36`, hold 1 for
the forward row). Check hosts get hold 0: every head, green included,
is overwritten there by the loop host's.

## Decisions

- D0. The forced `+refs/heads/*` of `post-receive.j2:53` is not changed
  here: `deployment/FR-1524` (approved) removes `main` and `green` from it.
  After it lands, a check-host copy ahead of the mirror's green is refused
  by the forward, which logs it, and does not lose it. Nothing in the
  forward moves the mirror's green forward, which is what `deployment/FR-1527` adds.
- D1. One writer of green per repository: the loop host's mirror. The
  check host proves and pushes, and the mirror stays the one truth that
  the forward copies out. Alternative rejected: exclude `green` from the
  check-host forward (`deployment/FR-1524` makes it fast-forward only instead). Two greens would then diverge, and the canary and
  the stable tag (`deployment/FR-487`) read 130's.
- D2. Fetch right before the proof, not at the timer: the proof proves
  the main the mirror holds at that minute, and the lease refuses a
  green that moved meanwhile.
- D3. The check host's push key may update `refs/heads/green` only.
  The mirror's pre-receive refuses any other ref from that key.

## Evidence

- Root cause of 2026-11-26 (stated by the orchestrator in this lane's brief,
  restated): the 178 proof moved green only in its own copy, and
  the 130 post-receive hook force-forwarded heads back.
- Code: `post-receive.j2:12-13` adds each check host with hold 0, and
  `post-receive.j2:53` pushes `+refs/heads/*:refs/heads/*` to it.
  `lagrange-green:75-80` reads and moves green in `$mirror`, the local
  mirror path the unit passes
  (`templates/lagrange-green-full.service.j2`, `ExecStart` per prepush row).
- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/account.yml:137-139` includes `green_full.yml` whenever the account has
  a prepush row, with no host condition.
- Load: 130 at load 21 to 25 on 16 cores during this lane (uptime
  17:31Z), and 178 idle under 16 on 32 cores (`ssh gate@178 cat
  /proc/loadavg`, see the lane report).

## Risks

- A check host that cannot reach the mirror proves nothing. It writes
  `lagrange-green-failed` with the reason, and green stays.
