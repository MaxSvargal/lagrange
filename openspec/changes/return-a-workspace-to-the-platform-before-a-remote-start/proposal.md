## Why

A sandbox that ever ran on the platform's own launcher has a workspace whose
entries `Hardening.Linux.prepare_workspace/1` handed to the sandbox uid
(`chown` to 2xxxxx, `.axonn-db.env` 0600). Since Lagrange 039db116a a stopped
sandbox placed on a remote gateway is launched there afresh
(`Lifecycle.start_or_launch/2` in
`packages/lagrange_hosting/lib/lagrange/hosting/lifecycle.ex:424`). The gateway reaches the workspace over NFS
with `all_squash` as the platform account (design D5 of
`place-sandboxes-on-a-remote-gateway-first`), so every request is checked as
uid 110. The start script's `. /workspace/.axonn-db.env` is refused and dash
exits 2: `{:app_would_not_start, 2}` (`## Evidence`).

## Evidence

- Axonn production, 2026-11-22 22:41 UTC (deploy of 824263c40, Lagrange
  039db116a) to 2026-11-23 08:16 UTC: 42 sandboxes, 500+ failed starts,
  24 `site.down` alerts. Every failing workspace holds a 0600 credential file
  owned by a sandbox uid.
- D5 says "the sandbox reads and writes its workspace because the server
  checks every request as the owner". That holds for a workspace the platform
  account owns, not for one a local start handed off. No step hands it back.
- Repair applied by hand on the platform host (root): entries owned by uids
  200000..265535 under the failing workspaces chowned to the platform account.
- Two more workspaces failed the same way at 08:29 and 08:36 UTC after a local
  start and a remote relaunch, so the hand-by-hand repair does not hold. The
  2.1 hotfix ships ahead of approval for that reason (2026-11-23).

## What changes

- Before a sandbox starts on a remote gateway, the platform host returns its
  workspace entries to the platform account (the reverse of the local
  hand-off), with the privilege the local hand-off already has. A local start
  keeps handing them to the sandbox uid as today.
- A start script that cannot read an environment file reports which file and
  why in the operation record, instead of a bare exit 2.

## Consumers

- Axonn: `ops/ansible` converges the gateway role, which now installs
  `/usr/local/sbin/lagrange-workspace-reclaim`, its sudoers entry and
  `/etc/lagrange/workspace-reclaim` on the platform host; no call change.
  Cost: one converge of the `gateway_workspace` tag after the pin bump.
  Escape hatch: removing the helper restores today's starts.
- Reelsberry: shares the helper on the same host through its own line in
  `/etc/lagrange/workspace-reclaim`; no call change.
  Cost: none until it places sandboxes on a remote gateway.
  Escape hatch: no line for its account, and the helper exits 77.

## Out of scope

- The squash setting itself (D5 stays).
- Moving running sandboxes (`hand-running-sandboxes-to-a-new-gateway`).
