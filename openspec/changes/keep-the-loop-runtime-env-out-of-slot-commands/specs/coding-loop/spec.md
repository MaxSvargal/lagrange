## ADDED Requirements

### Requirement: `coding-loop/FR-10330` - the loop runtime's build env stays out of slot commands

A command the runner spawns in a slot or worktree SHALL run with `MIX_BUILD_ROOT`, `MIX_BUILD_PATH`, `MIX_DEPS_PATH`, `MIX_LOCKFILE` and `LAGRANGE_PATH` unset unless the caller names one in its `env`, so the slot builds in its own `_build`.

#### Scenario: the runtime build root does not reach a slot command {#coding-loop/FR-10330/S1}
- **GIVEN** the runner process has `MIX_BUILD_ROOT` set
- **WHEN** a slot command runs through `Lagrange.Loop.Spawn.cmd/3`
- **THEN** the command sees no `MIX_BUILD_ROOT`, and a variable the caller names keeps its value

#### Scenario: a new slot command cannot skip the helper {#coding-loop/FR-10330/S2}
- **GIVEN** the sources of `lagrange_loop`
- **WHEN** a `System.cmd` outside `Spawn` does not go through `Spawn`
- **THEN** the scan fails naming its file and line

### Requirement: `coding-loop/FR-10390` - every child of the loop starts through one spawn helper

Every child process `lagrange_loop` starts SHALL start through `Lagrange.Loop.Spawn`: its env is the caller's with `MIX_BUILD_ROOT`, `MIX_BUILD_PATH`, `MIX_DEPS_PATH`, `MIX_LOCKFILE`, `LAGRANGE_PATH`, `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE` and the other git location variables unset unless the caller names or inherits one; it runs in its own process group under a required deadline, and that group is killed when the deadline passes (status 124), when the caller exits or when its port closes; its kept output is capped. The commit guards and gates of agent work run as `GATEHOUSE_ACTOR=agent`, never the inherited runner actor.

#### Scenario: a poisoned parent env does not reach a child {#coding-loop/FR-10390/S1}
- **GIVEN** the loop process has the runtime and git variables set to sentinels
- **WHEN** a child starts through `Spawn.cmd/3` naming `MIX_DEPS_PATH` and inheriting `LAGRANGE_PATH`
- **THEN** the child sees the named and inherited values and none of the other sentinels

#### Scenario: the deadline kills the whole process group {#coding-loop/FR-10390/S2}
- **GIVEN** a child that starts a grandchild and sleeps
- **WHEN** its deadline passes
- **THEN** the call returns status 124 and the grandchild is gone within seconds

#### Scenario: the caller's exit kills the whole process group {#coding-loop/FR-10390/S3}
- **GIVEN** a child with a grandchild started by an Erlang process
- **WHEN** that process is killed
- **THEN** the grandchild is gone within seconds

#### Scenario: a new spawn outside the helper fails the scan {#coding-loop/FR-10390/S4}
- **GIVEN** the sources of `lagrange_loop/lib`
- **WHEN** a `System.cmd`, `System.shell`, `Port.open`, `:os.cmd` or `:erlang.open_port` appears outside `Spawn` and the exempt file
- **THEN** the scan fails naming its file and line

#### Scenario: the loop's entry points start clean children {#coding-loop/FR-10390/S5}
- **GIVEN** a poisoned parent env with `GATEHOUSE_ACTOR=runner` and a `mix`, `git` and agent CLI on `PATH` that record their env
- **WHEN** `TaskGate.guards/2`, `Gate.check/4`, `MainStatic.check/2`, `Worktree.prepare/2` and `Cli.turn/2` run with no command stub
- **THEN** no sentinel reaches any child, and the guard, gate and agent children run as `GATEHOUSE_ACTOR=agent`

#### Scenario: a read-only edit blocks under a runner actor {#coding-loop/FR-10390/S6}
- **GIVEN** a real git repo whose approved spec a coder edited, and a loop process with `GATEHOUSE_ACTOR=runner`
- **WHEN** the commit guards run
- **THEN** `readonly` blocks and the check is gaming
