## ADDED Requirements

### Requirement: `coding-loop/FR-723` - a loop task gate runs on the seat that finishes first

Before it runs a `precommit` gate without a `verify_host`, the run's check SHALL take the remote seats `Gatehouse.HeavyRun.Remote.seats/1` gives for the worktree and the report of each, and decide with `Gatehouse.HeavyRun.Route.decide/4` for the kind `mix precommit`. The local report SHALL carry the local seat's duration for `mix precommit` from its seat history, or else from its passed `precommit` gate runs. When that decision is local only because no seat knows a duration, and the local five-minute load is at or over its ceiling, the check SHALL take the remote seat under its ceiling with the most free cores. A remote choice SHALL run `mix gatehouse.remote precommit --seat NAME` in the worktree with the check's environment, and read its output and exit status as a local run's output and exit status are read (`coding-loop/FR-003`, `coding-loop/FR-525`). The gate log SHALL begin with the route line and name the seat. A green remote run whose host tree is the check's tree SHALL record an `ok` `precommit` verdict on that tree, naming the seat. A remote run that the seat refused, or whose connection was lost after it started (exit 255), SHALL run locally, with the reason kept in the log. A local precommit SHALL append its seconds and exit to the seat history as `mix precommit`. With `GATEHOUSE_LOCAL_ONLY=1`, with no seats, or with a `verify_host`, the check SHALL run as before.

#### Scenario: an overloaded loop host sends the gate to the check host {#coding-loop/FR-723/S1}
- **GIVEN** a worktree whose local seat has load 47 over ceiling 24 and no `mix precommit` duration, and a remote seat `check-178` with load 14 over ceiling 48
- **WHEN** the run's check runs `precommit` and the remote command prints the seat line and a summary line naming `test`, then exits 1
- **THEN** the remote command ran with `precommit --seat check-178`, the local gate did not run, the check failed with the finding of step `test`, and its log begins with a route line ending `-> check-178`

#### Scenario: a local-only run never asks a seat {#coding-loop/FR-723/S2}
- **GIVEN** the same seats and `GATEHOUSE_LOCAL_ONLY=1`
- **WHEN** the run's check runs `precommit`
- **THEN** the local gate runs with `precommit --base main --json`, and the remote command does not run

#### Scenario: a refused remote run falls back to the local gate {#coding-loop/FR-723/S3}
- **GIVEN** the overloaded local seat of S1
- **WHEN** the remote command exits 1 without printing the seat line
- **THEN** the local gate runs, the check takes its verdict, and the log keeps the remote command's output

#### Scenario: a green remote run records the tree's verdict {#coding-loop/FR-723/S4}
- **GIVEN** the overloaded local seat of S1
- **WHEN** the remote command prints the seat line with the check's tree and exits 0
- **THEN** the check passes, and the worktree's verdicts hold an `ok` `precommit` verdict on that tree naming `check-178`

#### Scenario: an idle local seat keeps the gate {#coding-loop/FR-723/S5}
- **GIVEN** a local seat under its ceiling with a `mix precommit` duration of 600 s, and a remote seat under its own with the same duration and a transport of 60 s
- **WHEN** the run's check runs `precommit`
- **THEN** the local gate runs and the remote command does not

#### Scenario: a local precommit leaves its duration {#coding-loop/FR-723/S6}
- **GIVEN** no seat history
- **WHEN** a local `precommit` check passes
- **THEN** the seat history holds one `mix precommit` row with exit 0
