## Why

The only red of train train98-1128 was `packages compile alone`, in the starter product's release boot
(`ops/lib/starter.ex:92`). Lane kitobjfix-1128 found the cause (report `/home/dev1/lanes/kitobjfix-1128.md`, design.md
`## Evidence`): rootless docker on 178 picked the ephemeral host port 127.0.0.1:32794 for the throwaway Postgres
(`-p 127.0.0.1::5432`, `ops/lib/starter.ex:96`), another socket held it, `docker run -d` printed the container id and
exited 125, and the `{id, 0}` match (`ops/lib/starter.ex:93`) raised `no match of right hand side value: {"1e6f...\n",
125}`. The step's own log keeps only that tuple; the docker line is only in the train log. The two later docker calls
match the same way (`ops/lib/starter.ex:103`, `ops/lib/starter.ex:112`). The gate's hint for the step says to edit "the
package file and line the compiler above" (`ops/lib/gates.ex:582`), which points a coder at the product for a host
race.

The lane could not prove the step alone either: the lane-gate entry accepts only step names of
`[A-Za-z0-9._-]` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:138`), and the step's
name has spaces (`ops/lib/gates.ex:579`). The quoted name is refused there, and the slug `packages_compile_alone` passes
the wrapper and is then refused by `gatehouse.step` (`packages/gatehouse/lib/gatehouse/step_run.ex:94`). Only a whole
prepush or a train runs it.

Searched first (`starter`, `docker`, `step name`, `step:` over open drafts' proposals): no open draft covers these.
`write-the-product-preset-into-the-scaffold` names `ops/lib/starter.ex` for the starter's precommit only.

## What Changes

- **`platform/FR-342`: the starter's docker calls raise a named error.** Each `docker` call of `Ops.Starter.boot!/2`
  that exits non-zero raises a `Mix.raise` naming the docker command, its exit status and its output, with docker's
  stderr captured, and a docker failure is reported as environment, not with the compiler hint.
- **`platform/FR-343`: the starter's Postgres survives a port bind race.** When `docker run` fails with `address
  already in use`, the starter removes the container and runs it again, up to three tries, each on a port of its own;
  a check host may give a fixed-port pool instead (`LAGRANGE_STARTER_PG_PORTS`), from which the starter takes the
  first free port.
- **`deployment/FR-1615`: a step name with spaces is addressable by `lagrange-lane-gate step:`.** The entry accepts a
  slug where `_` stands for a space, and `gatehouse.step` resolves a slug to the one step whose name it matches, so
  `step:packages_compile_alone` runs `packages compile alone`.

## Non-Goals

- Moving the starter's Postgres into the test kit's containers.
- Renaming steps; the slug keeps every name as it is.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-342` and `platform/FR-343`, beside `platform/FR-076`.
- `deployment`: adds `deployment/FR-1615`.

## Consumers

- `ops/lib/starter.ex`: every gate that runs `packages compile alone` (prepush, trains, check hosts).
  Cost: up to two more `docker run` calls on a bind race; one env variable on a check host that wants a pool.
  Escape hatch: unset `LAGRANGE_STARTER_PG_PORTS` keeps docker's own port choice with the retry.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Starter reds shown as a bare MatchError | 1 (train98-1128) | 0 |
| Steps with spaces runnable through `lagrange-lane-gate step:` | 0 | every one |

## Impact

- `ops/lib/starter.ex` (`boot!/2`), `ops/lib/gates.ex` (the step's environment class).
- Package `lagrange_host`: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`.
- Package `gatehouse`: `Gatehouse.StepRun` (the slug lookup).
