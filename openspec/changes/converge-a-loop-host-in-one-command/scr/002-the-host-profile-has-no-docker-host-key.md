# SCR-002: coding-loop/FR-140 lists the host profile's keys, so docker_host cannot be added by a task

Status: accepted

Recommended: add `docker_host` as a ninth key of the host profile in `coding-loop/FR-140`, with the loop exporting it as `DOCKER_HOST` to every process it starts, and let task 4.4 land it.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-140`, against `deployment/FR-252`, `deployment/FR-250` and `deployment/FR-251/S5` of this change
Iterations affected: 0 (found by task 4.4 before any code)
Cost to date on this criterion: $0.00

## Current text

`coding-loop/FR-140` (change `run-the-loop-the-same-on-every-host`):

> The profile SHALL hold only the keys `name`, `root`, `database`,
> `service`, `lanes`, `plan`, `weekly_tokens` and `reserve`; the loop
> SHALL refuse to start on a profile holding any other key, naming the
> key and the file.

`Lagrange.Loop.HostProfile` implements this with the closed list
`[:name, :root, :database, :service, :lanes, :plan, :weekly_tokens, :reserve]`
and its S1 refuses every other key.

`deployment/FR-252` of this change, as SCR-001 rewrote it, SHALL write
`docker_host: "unix:///run/user/<uid>/docker.sock"` into the account's
host profile, and `deployment/FR-250` and `deployment/FR-251/S5` read it.

## Why the loop cannot satisfy it

A profile holding `docker_host` makes the loop refuse to start, naming
`docker_host`, which is exactly what `coding-loop/FR-140/S1` grades. The
converge would write a file the loop it provisions refuses. Task 4.4
says to stop here when FR-140 lists the keys, and it does.

## Fault layer

Spec

The list of keys is a requirement of an approved change. No task can add
a key without contradicting its S1.

## Proposed replacement

`coding-loop/FR-140` becomes:

> The profile SHALL hold only the keys `name`, `root`, `database`,
> `service`, `docker_host`, `lanes`, `plan`, `weekly_tokens` and
> `reserve`; the loop SHALL refuse to start on a profile holding any
> other key, naming the key and the file. A profile `docker_host`, a
> non-empty string, SHALL be exported as `DOCKER_HOST` to every process
> the loop starts, and a profile without it SHALL export none.

with a scenario S4: a profile holding `docker_host:
"unix:///run/user/1001/docker.sock"` starts a process whose environment
holds that `DOCKER_HOST`, and a profile without it starts one whose
environment holds none the profile set.

## Behavior change?

**YES**

The loop reads one more key and exports one more variable to the
processes it starts. A host that sets no `docker_host` behaves as before.

## Consequence until accepted

Blocked: 4.4; the `docker_host` write of 3.5; the profile row of 4.2;
the `docker` row of 5.1 reads the account's default rootless socket
`/run/user/<uid>/docker.sock` instead of the profile until then.
Everything else in 3.5, 4.1, 4.2 and 5.1 proceeds.

## Decision

By: person
Date: 2026-11-07
Rationale: as recommended
