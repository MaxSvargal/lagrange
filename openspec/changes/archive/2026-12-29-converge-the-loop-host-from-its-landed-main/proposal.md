## Why

A fix to the loop host's roles reaches the host only when a person's machine runs `mix host.converge`. Nothing does it by itself, so a landed fix does not work until somebody remembers it. The steward's own act for it answers that no mechanism exists (`packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:146`).

## Evidence

- 2026-12-28, loop host 178: `/etc/lagrange/lagrange-source` named 6de4310627 while `main` was at c054bd9eda. The wrapper `lagrange-mix` on the host was of 27.12 and gave each seat a task gate path the seat cannot read. The fix, 806a9c7bd3, landed at 14:21 and reached the host at 17:15, when an operator converged it.
- The steward policy of that host already grants the act (`converge-loop-host`, trigger: a `converge` verdict row), and `packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex` answers `mix host.converge --check names no changed roles yet`: no mechanism stands behind the grant.
- A full converge from outside takes over 30 minutes over ssh, and a person or an orchestrator has to start it.

## What Changes

- **`deployment/FR-12260`.** A landing on the main of one named mirror asks the host to converge itself. A root unit runs the play with the roles of the landed commit, only when a role or `services.env` differs, and ends in a `converge` verdict row. A refusal or a failure fails the unit, which the health pass turns into an inbox alert.
- **`deployment/FR-12261`.** An operator's converge leaves on the host what that run needs: the play, its inventory and its values. The act is off by default.

## Non-Goals

- Products' production hosts, staging and the hosts of other fleets.
- The inventory and the playbook of the host repository: a change there still needs an operator's converge.
- A rollback run. A failed play leaves the converged commit as it was, and the next landing runs from there.
- `converge-the-loop-mix-alone-by-its-tag` keeps its place: a narrower tag shortens a converge, whoever starts it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-12260` and `deployment/FR-12261`.

## Metric

- Time from a landed role change to the installed file on the loop host: under 60 minutes with nobody acting (about 3 hours on 2026-12-28, and only because an operator looked).

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/`: `defaults/main.yml`, `tasks/main.yml`, `tasks/mirrors.yml`, `tasks/self_converge.yml`, `templates/post-receive.j2`, two unit templates and `files/lagrange-self-converge`.
- Security: whatever lands on that main runs on the host as root. Before this change it did so at the next operator's converge; now nobody stands between. The guards are the gates and the review before a landing, the request directory that only the loop owner writes, and the switch.
- Tests in `packages/lagrange_host/test/`. Package `lagrange_host`. No app, resource or new module.
