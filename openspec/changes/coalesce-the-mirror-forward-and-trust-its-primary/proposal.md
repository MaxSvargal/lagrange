## Why

Incident 2026-12-13, measured by the orchestrator: check host 130 (16 cores) ran at load 160 to 186 with about 2160
hung `hooks/pre-receive` and as many `git-receive-pack /srv/git/resher.git`, 2079 of them older than 1 h (oldest
37 h), 2176 ssh sessions, 50% system CPU from fork churn and 7 GB of swap. 130's RESHER main stayed at ee220221e
(2026-12-10), 1078 commits behind 178.

- 178, the git primary, forwards every push to 130's mirror from the background forward of
  `packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2` (`deployment/FR-303`, `deployment/FR-455`, `deployment/FR-1529`, `deployment/FR-2302`): one forward per push, with no
  timeout and no coalescing.
- 130's mirror runs `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-msgcheck-pre-receive`
  (`deployment/FR-604`) on every push, the forwarded ones included.
  Since 2026-12-10 18:50 RESHER main holds Cyrillic commit messages (the owner lifted the English-only rule for RESHER
  that day, `verification/FR-1041`), and every forward of main was refused.
- Each refused forward judged all 1078 new commits again, one `git log | grep | cut | tr` chain per sha. With over
  4000 pipes per user, Linux shrinks new pipe buffers to one page and the hooks blocked in `pipe_write`.
- Nobody noticed for 2.5 days: no alert follows a forward that a target refuses again and again.

The forward target already admits a forwarded push only from the forwarders it lists (`deployment/FR-2043`,
`deployment/FR-2047`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-msgcheck-pre-receive:13-16`). The primary judged the commits when they landed there, so the target judged them a second
time, with no extra protection.

## What Changes

- **The primary judges, the target does not judge again (`deployment/FR-9179`).** A forward target's mirror admits a
  push whose `lagrange-forward` option names a host its `lagrange-forward-target` lists without running the message
  check. A push that reaches a mirror directly is still judged by `deployment/FR-604`, the pushed tip's
  `text: [cyrillic: :allow]` included.
- **One forward per mirror and target at a time, coalesced, each git call under a timeout (`deployment/FR-9178`).**
  The forward takes `flock -n` on `forward-lock-ID`, ID being the `cksum` of the target URL. A push that finds it
  held leaves its deletions in `forward-pending-ID` and returns; the running forward pushes again while a mark is
  left. Each `git push` and `git ls-remote` runs under `timeout` (`lagrange_forward_timeout_s`, default 300 s). A
  timeout is written to `forward.state` as `refused: timeout`. Every refused forward adds one to
  `forward-refused-ID` (`COUNT SINCE URL`), and the first forward that lands removes it.
- **An alert instead of a silent retry (`deployment/FR-9180`).** The health collector reads each mirror's
  `forward-refused-*` and writes `forward-host.txt` for a target refused `lagrange_health_forward_refusals` (3) times
  in a row or refused for over `lagrange_health_forward_behind_s` (1800 s). The health pass raises a person alert
  `forward:refused:REPO:URL` per line, and resolves it when the line goes.

## Non-Goals

- The text setting of a direct push: `deployment/FR-604` already reads the pushed tip's `text: [cyrillic: :allow]`
  (draft `let-a-mirror-follow-the-products-cyrillic-choice`). That rule stays as it is (design D2).
- A forward to a check host listed in `lagrange_loop_check_hosts` that sends no `lagrange-forward` option, outside
  a fleet: its mirror has no `lagrange-forward-target`, so it still judges. Under a fleet, rows carry
  `forward_from` (`deployment/FR-2302`).
- A cheaper message check (one `git log` over the range instead of one chain per sha): a direct push carries few new
  commits.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-9178`, `deployment/FR-9179`, `deployment/FR-9180` added. They narrow
  `deployment/FR-604` (a forwarded push is not judged) and `deployment/FR-303` (a forward runs once at a time per
  target and ends at a timeout).

## Impact

`packages/lagrange_host`: `templates/post-receive.j2`, `files/lagrange-msgcheck-pre-receive`,
`files/lagrange-health-units`, `templates/lagrange-health.service.j2`, `defaults/main.yml` of the `loop_host` role.
`packages/lagrange_loop`: `Lagrange.Loop.HealthPass.Units`. Delivery is a converge of the `loop_host` role on 130 and
on 178.

## Consumers

- Lagrange's `packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2`, for every product mirrored
  on a fleet: no visible change while forwards land; a target that refuses three times raises one person alert.
- RESHER: its forwards from 178 land on 130 again; 130's main follows 178's main.

Cost: a converge of `loop_host` on each mirror host.

Escape hatch: restore the previous hook files from git.

## Metric

- Hung `pre-receive` processes on 130: about 2160 on 2026-12-13. Target 0, and 130's load under 16.
- RESHER main on 130 behind 178: 1078 commits on 2026-12-13. Target: equal within 5 min of a push.
- Time from the third refused forward to an alert: 2.5 days (never) on 2026-12-13. Target: one health pass (2 min).
