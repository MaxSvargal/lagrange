## ADDED Requirements

### Requirement: `coding-loop/FR-1660` - a coder's focused tests go where the precommit route sends them

`mix lagrange.focus PATH[:LINE] ...`, run from a slot's checkout root, SHALL
check its paths as the lane gate's files entry (`deployment/FR-1623`) does
and SHALL exit 2 with a usage line for a path it would refuse, before it asks
any route. It SHALL then ask `Lagrange.Loop.Gate.Route.choose/2` for the kind
`mix precommit`, with the same seats, rules and fallbacks as a slot's
precommit: a route that raises is local. On a remote seat it SHALL send the
checkout's tree as a bundle (`Lagrange.Loop.Gate.Bundle.send/3`) to that
seat's `files:` entry, print the seat's output and exit with its status. A
seat that does not start the run (no seat line, exit 75 among them), a bundle
that cannot be sent, or a run lost with exit 255 after its seat line SHALL
print one `route: SEAT ... ; running here` line and run the files here. A
local route SHALL print its route line, when there is one, and run the files
here. Here SHALL be one `MIX_ENV=test mix test` per directory that holds a
file's first `test/`, each file relative to it, with the checkout's `deps/`
as `MIX_DEPS_PATH` when that directory has none.

#### Scenario: a remote route sends the files gate {#coding-loop/FR-1660/S1}
- **GIVEN** a route that picks the seat `check` and a seat that answers its seat line, one failure and exit 2
- **WHEN** `packages/a/test/a_test.exs:3` and `test/b_test.exs` run
- **THEN** the seat gets `files:packages/a/test/a_test.exs:3,test/b_test.exs`, nothing runs here, the route line and the seat's summary are printed and the exit is 2

#### Scenario: a local route runs here {#coding-loop/FR-1660/S2}
- **GIVEN** a route that says local with a line, one with no seats and no line, and one that raises
- **WHEN** the same files run
- **THEN** no seat is called, the files run here in two groups, and the output is the route line, nothing, or `route mix precommit: no report -> local`

#### Scenario: a seat that refuses or loses the run leaves it here {#coding-loop/FR-1660/S3}
- **GIVEN** a seat that answers exit 75 below its floor, a bundle that cannot be sent, and a seat that starts and then loses the connection with exit 255
- **WHEN** the files run with a local run that exits 3
- **THEN** each prints its `route: check ...; running here` line and exits 3

#### Scenario: a local run is one mix test per directory {#coding-loop/FR-1660/S4}
- **GIVEN** a checkout with `deps/` and a package `packages/own` with its own `deps/`
- **WHEN** the groups of four files in three directories are asked
- **THEN** they are the directories in the files' order, each file relative to its directory, `MIX_DEPS_PATH` set only for the package without `deps/`

#### Scenario: a path the entry would refuse ends with 2 {#coding-loop/FR-1660/S5}
- **GIVEN** no path, `lib/a.ex`, `src/a_test.exs`, a path with `..`, a non-numeric line and a glob
- **WHEN** each runs
- **THEN** each exits 2 with its reason and the usage line before any route is asked; an absolute path inside the checkout is made relative

### Requirement: `coding-loop/FR-1661` - the coder prompt names the focused test command

The coder system prompt's `<long_jobs>` block SHALL tell the coder to run
focused tests with `mix lagrange.focus PATH[:LINE] ...` from the checkout's
root and never with a bare `mix test`, and its Good line SHALL be a
`mix lagrange.focus` run of a test file with an explicit timeout. The task
SHALL be the loop's `Mix.Tasks.Lagrange.Focus`.

#### Scenario: long_jobs names the one focused test command {#coding-loop/FR-1661/S1}
- **GIVEN** the coder system prompt
- **WHEN** its `<long_jobs>` block is read
- **THEN** its first line names `mix lagrange.focus PATH[:LINE] ...` and "never a bare `mix test`", its Good line runs `mix lagrange.focus` on a `_test.exs` file with a timeout, and the task resolves to `Mix.Tasks.Lagrange.Focus`
