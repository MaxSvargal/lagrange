## Why

`converge-a-loop-host-in-one-command` clones a loop checkout once and never moves it
(its design D6). On the dev server an account's checkout stayed at an old commit while
the host profile template kept gaining keys. `mix lagrange.loop setup` in that old
checkout then refused: the host profile held `docker_host`, which that commit's
`Lagrange.Loop.HostProfile` does not accept. The setup failed the whole converge, so
every other account and repository stopped behind it.

Two defects, one cause each. A checkout never follows the mirror even when nothing local
stands in the way. A setup that fails for one account and repository fails the converge
for all of them.

## What Changes

- A checkout whose origin is the mirror, which is on the row's branch with a clean
  worktree and is strictly behind the mirror's branch fast-forwards, as the account,
  before the setup state is read (`deployment/FR-253`). Any other checkout stays where it
  is and draws a `warning:` naming why: dirty, another branch, detached, diverged, ahead.
  Nothing is reset, cleaned or checked out.
- A failing setup for one account and repository is recorded: the converge goes on, no
  stamp is written so the next converge runs it again, and a `warning:` names the account,
  the repository and the last lines of the error (`deployment/FR-253`).
- `mix host.probe --loop` warns for a clone whose stamp is missing or no longer matches
  the clone's `mix.lock` and the host profile (`deployment/FR-251` reading, scenario
  `deployment/FR-253/S5`).

## Non-Goals

- Resetting, cleaning or checking out a checkout a person has touched.
- Pushing to a mirror or merging a branch.
- Failing the converge after the warnings. A person reads the warnings and the probe.

## Impact

- `packages/lagrange_host`: `priv/ansible/roles/loop_host/tasks/repo.yml`,
  `priv/bin/probe-loop.sh`, and the tests `loop_host_checkouts_test.exs` and
  `host_probe_loop_test.exs`.
- Capability: `deployment`.

## Consumers

- `packages/lagrange_host/priv/ansible/roles/loop_host`, whose loop accounts' checkouts now follow the mirror when clean.
  Cost: one extra read and fetch per checkout per converge.
  Escape hatch: a checkout with a local commit, a dirty worktree or another branch is
  left alone.
- `packages/lagrange_host/lib/mix/tasks/host.converge.ex`, which no longer exits non-zero for a failed setup.
  Cost: a failed setup shows as a warning.
  Escape hatch: the probe at the end of the converge names it.
