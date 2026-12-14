## Why

`mix host.converge` runs `ansible-playbook` once and reports any non-zero
exit as one `fail` row
(`packages/lagrange_host/lib/mix/tasks/host.converge.ex:243`). A
connection reset or a `sudo` timeout in the middle of a play fails the
whole converge, and the person or orchestrator reruns the full play by
hand. A pin whose sha the host repository's source does not hold fails
only after the play has started.

## Evidence

- One platform pin raise on 2026-12-14 took five converges of two hosts:
  one failed because the second host repository's source mirror did not
  hold the pinned sha, three on an ssh connection reset or a `sudo`
  timeout mid-play, each rerun from the start by hand with
  `ANSIBLE_SSH_RETRIES` and `ANSIBLE_TIMEOUT` set in the shell.
- No requirement of `deployment` names a retry or a pin preflight for a
  converge (`deployment/FR-414`, `deployment/FR-486` and
  `deployment/FR-1613` cover what a converge reports and checks after it
  ran).

## What Changes

- **A pin preflight.** Before any host step `mix host.converge` reads the
  `lagrange` pin's source with `git ls-remote` (or `git cat-file` on a
  local path) and refuses with one `fail` row naming the source and the
  sha when the source does not hold it.
- **A transient fault is retried.** The converge runs the play with ssh
  retries and a connect timeout set in its environment, and when the play
  exits with ansible's unreachable status (4), or its output names a
  connection reset or a privilege-escalation timeout, it reruns the play
  up to two times, each with a `retry` row naming the fault. A task
  failure (exit 2 without those faults) is never retried.

## Non-Goals

- Moving or reporting a lagging pin: `keep-each-hosts-platform-pin-at-main`.
- Retrying a failed task, or a converge in check mode that reported a
  change.

## Impact

- `packages/lagrange_host/lib/mix/tasks/host.converge.ex`,
  `packages/lagrange_host/lib/lagrange_host/source.ex`, their tests with a
  fake runner (no ssh in a gate).
- A `deployment` requirement for each bullet when the change is approved
  and switched to the `lagrange` schema.

## Consumers

- Every host repository that runs `mix host.converge` (a product's check
  host and loop hosts): a transient ssh or sudo fault no longer needs a
  rerun by hand, and a pin its source lacks is refused before any host
  step.
