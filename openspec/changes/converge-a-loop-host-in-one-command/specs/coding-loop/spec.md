## MODIFIED Requirements

### Requirement: `coding-loop/FR-140` - a host profile sets only where and how much, never how

Every host SHALL run the same loop code with the product's `loop:`
settings read from the base. The loop SHALL read a host profile from
the file `LAGRANGE_LOOP_HOST` names, or from
`$XDG_CONFIG_HOME/lagrange/loop_host.exs` when the variable is unset,
and SHALL use every default when no file exists. The profile SHALL hold
only the keys `name`, `root`, `database`, `service`, `docker_host`,
`lanes`, `plan`, `weekly_tokens` and `reserve`; the loop SHALL refuse to
start on a profile holding any other key, naming the key and the file. A
profile `docker_host`, a non-empty string, SHALL be exported as
`DOCKER_HOST` to every process the loop starts, and a profile without it
SHALL export none. A profile value for `lanes`, `plan`, `weekly_tokens`
or `reserve` SHALL replace the `loop:` value on that host only, and
`status` SHALL print the profile's path and each value it supplied
beside the value it replaced.

#### Scenario: a behaviour key in the profile {#coding-loop/FR-140/S1}
- **GIVEN** a host profile holding `repairs: 5`
- **WHEN** `mix lagrange.loop watch` starts
- **THEN** it refuses, naming `repairs` and the profile's path, and no run starts

#### Scenario: no profile {#coding-loop/FR-140/S2}
- **GIVEN** no file at the profile path and `LAGRANGE_LOOP_HOST` unset
- **WHEN** `status --json` runs
- **THEN** the profile block names no file, `root` is the checkout's sibling `_loop`, `service` is `none`, and the budgets equal the `loop:` values

#### Scenario: a budget from the profile {#coding-loop/FR-140/S3}
- **GIVEN** `loop: [lanes: 3]` on the base and a profile holding `lanes: 1`
- **WHEN** `status --json` runs
- **THEN** it reports lanes 1 from the profile beside 3 from `loop:`, and no second turn starts while one runs

#### Scenario: a container engine socket in the profile {#coding-loop/FR-140/S4}
- **GIVEN** a host profile holding `docker_host: "unix:///run/user/1001/docker.sock"`
- **WHEN** the loop starts a process
- **THEN** that process's environment holds `DOCKER_HOST` with that value, and a profile without `docker_host` leaves `DOCKER_HOST` as it was

## ADDED Requirements

### Requirement: `coding-loop/FR-219` - a detached start checks its plan first and starts a line once

`mix lagrange.loop run CHANGE... --detach` (`coding-loop/FR-008`) SHALL
first run, in the foreground, what `run CHANGE... --dry-run` runs and the
start's preflight (`coding-loop/FR-021`); a refusal SHALL print its
reasons, exit 1 and start no process. When a detached loop whose first
change is the same change is running from the same checkout, the command
SHALL print that loop's id, its log path and the log's last 5 lines,
exit 0 and start nothing. Otherwise it SHALL detach and print the new
loop's id and its log path, a file under the loop's root that the
detached run appends to and ends with its exit status.

#### Scenario: a refused dry run starts nothing {#coding-loop/FR-219/S1}
- **GIVEN** a change whose strict validation fails
- **WHEN** `mix lagrange.loop run C --detach` runs
- **THEN** it prints the validation reason, exits 1, and no detached loop exists afterwards

#### Scenario: the same line twice {#coding-loop/FR-219/S2}
- **GIVEN** a detached loop of `C` running from this checkout
- **WHEN** `mix lagrange.loop run C --detach` runs again
- **THEN** it prints the running loop's id, its log path and 5 log lines, exits 0, and exactly one loop of `C` runs

#### Scenario: a clean start {#coding-loop/FR-219/S3}
- **GIVEN** a change whose dry run and preflight pass
- **WHEN** `mix lagrange.loop run C --detach` runs
- **THEN** it prints a loop id and a log path and exits 0 while the loop goes on, and the log grows after the command has returned
