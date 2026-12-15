# Start every agent turn ready to work

## Why

Owner, 2026-12-15: nothing may prevent an agent from starting work. On host 178
from 2026-12-13 to 15, 373 coder turns ended with no edit. A third of them were
the platform's own faults: the watch reaped a loop while the runner's own `mix`
child still ran, a turn as a pool user found no docker socket for its test
database, an answered run merged a base whose `mix.lock` its deps missed, the
per-account build copy kept relative `priv` links that pointed nowhere, and a
turn had no `LAGRANGE_LOOP_HOST`. An empty turn raised an item with no cause, so
the same fault came back each day. The counts and their sources are in the
design's `## Evidence`.

## What changes

- The watch counts the runner's own `mix` children (format, a gate step, deps,
  compile) as work, so a loop busy in them is not reaped (`coding-loop/FR-10149`).
- An answered run that merges its base brings the slot's git deps to the merged
  lock before the turn, else holds on `env:slot-deps` (`coding-loop/FR-10150`).
- A turn as a pool user gets a build copy whose relative links resolve, and the
  loop host's `LAGRANGE_LOOP_HOST` (`coding-loop/FR-10151`).
- An empty turn names its cause, classified from its error line, in the
  harness fault, the alert key and the run's ask (`coding-loop/FR-10152`).
- The `loop_host` role gives each pool user lingering, subordinate ids and a
  rootless engine of its own, so its turn finds its docker socket
  (`deployment/FR-9344`).

## Impact

- Apps: lagrange_loop (`Lagrange.Loop.Watch`, `Lagrange.Loop.Runner`,
  `Lagrange.Loop.Agent.Cli`, `Lagrange.Loop.Health`), lagrange_host (role
  `loop_host`: `linger.yml`, `group.yml`, `subids.yml`, `docker.yml`,
  `docker_account.yml`).
- The roles take effect on 178 after the orchestrator's converge.
