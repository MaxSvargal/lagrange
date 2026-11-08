## Why

The orchestrator proves a branch on the loop host with `mix prepush` by a long hand command:
`systemd-run` as root with a dozen settings, `lagrange-as`, a fetch, a detached checkout, a clean, `mix deps.get`, the
gate, and a log and exit file named by the sha. It is easy to get wrong and it needs root. The
account can do the same in its own `systemd --user` manager, which lingering already keeps alive.

## What Changes

- The loop_host role installs `/usr/local/bin/lagrange-prepush`. A repository row marked
  `prepush: true` makes the role write the account's `~/.config/lagrange/prepush.env` (clone,
  logs, `DOCKER_HOST` and `lagrange-as` from the role's own variables) and clone the mirror to
  `~/prepush/<repo>` (`deployment/FR-256`).
- `lagrange-prepush BRANCH [SHA]`, run by the account, starts the transient user unit
  `lagrange-prepush-<shortsha>` that fetches, checks out the sha detached, cleans except
  `deps` and `_build`, runs `mix deps.get` and `mix prepush`, writes `prepush-<shortsha>.log`
  and `.exit`, and returns at once, printing the unit, log and exit paths.
- `lagrange-prepush --wait SHORTSHA` blocks until the exit file exists, prints the log's failing
  lines on a failure and exits with the recorded code.
- A second run while one is active for the account is refused with the unit's name.

## Non-Goals

- Running as root, or on an account without lingering.
- A probe row: the helper's settings file is the converge's output, and the next converge restores it.
- Cancelling a run, or queueing a second one.

## Impact

- `packages/lagrange_host`: `priv/ansible/roles/loop_host/files/lagrange-prepush`,
  `templates/prepush.env.j2`, `tasks/prepush.yml`, `tasks/account.yml`, `tasks/checkouts.yml`,
  `defaults/main.yml`, and the test `loop_host_prepush_test.exs`.
- Capability: `deployment`.

## Consumers

- `packages/lagrange_host/priv/ansible/roles/loop_host`: one file install per converge, and per account that works in a prepush repository one env file and one clone of the mirror.
  Cost: a clone on first converge.
  Escape hatch: a repository row without `prepush: true` changes nothing.
- The orchestrator's hand command on the loop host, replaced by `lagrange-prepush`.
  Cost: none; the hand command still works.
  Escape hatch: the same command.
