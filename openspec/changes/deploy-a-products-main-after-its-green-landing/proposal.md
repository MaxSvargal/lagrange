## Why

A product's hotfix reaches production only through an orchestrator's chat:
wait for the prepush, push `main` to the CI host's mirror with an ssh
keepalive, run `mix host.deploy`
(`packages/lagrange_host/lib/mix/tasks/host.deploy.ex:32`), run `mix host.converge`, then read the
host back. Every step waits on a session that can drop.

## Evidence

- 2026-11-23, Axonn hotfix `land/loop-dotenv-1123`: the prepush was started
  from a chain of shell scripts on the Mac. The attach of run 1123h exited
  255 when ssh dropped, while the run went on on host 217; the next run, the
  push and the deploy waited on the session to notice.
- The canary already has the shape this needs (`deployment/FR-418`): the
  mirror's `post-receive`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2`)
  writes a request file and a path unit
  (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-canary.path.j2`) of the loop
  account runs a oneshot. A deploy has no such unit.

## What Changes

- **A green landing of `main` deploys the product (`deployment/FR-1496`).**
  A product opts in with `land: [deploy: [host: ALIAS]]` in its
  `.gatehouse.exs`. When its mirror on the CI host receives a `main` head
  whose tree has a recorded green prepush, the `post-receive` hook writes a
  deploy request and returns. A path unit of the loop account runs
  `mix host.deploy --host ALIAS` for that sha in the product's checkout, at
  most one at a time per product; a newer request supersedes a queued one.
- **The result is a verdict row and a notice.** `deployed` with the sha and
  the seconds, or `failed` with the step and the last lines of its log. A
  failure stops nothing else and leaves the release the deploy left
  (`host.deploy` keeps its own rollback). The operator's notice channel gets
  one message per result.
- **A head with no green prepush deploys nothing** and records `skipped`
  with the reason.

## Non-Goals

- No converge after the deploy; a converge stays a person's or the
  orchestrator's command.
- No deploy of a branch other than `main`.
- No new credential path: the CI host's deploy key for ALIAS is a person
  step.

## Capabilities

### New Capabilities

- `deployment/FR-1496`: a green landing of `main` deploys the product.

## Impact

`packages/lagrange_host` (mirror hook, loop host role: a path unit and a
oneshot service, the verdict row), `packages/gatehouse` (the `land: deploy:`
key and its config check).

## Consumers

- Axonn on host 217: `land: [deploy: [host: "axonn-prod"]]`.
  Cost: one converge of 217 and the person step for the deploy key.
  Escape hatch: leave `deploy:` unset; landing behaves as today.

## Metric

Minutes from a green prepush of a hotfix to the release on its host: about
60 on 2026-11-23 with a session driving it; target under 10 with none.
