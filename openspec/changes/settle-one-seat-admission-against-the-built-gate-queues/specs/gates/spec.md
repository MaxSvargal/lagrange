## ADDED Requirements

### Requirement: `gates/FR-086` - one status names every gate wait on the machine

`mix gatehouse.heavy status` SHALL list, beside the heavy tickets, every
gate run waiting for a gate slot (`testing/FR-1181`) and every gate run
waiting before its compile (`testing/FR-1317`), each with its worktree, its
place in its order, the holder it waits on (pid and worktree) and the
seconds it has waited. A waiter whose pid is gone SHALL be left out and
named once as stale.

#### Scenario: a slot waiter is listed {#gates/FR-086/S1}
- **GIVEN** one gate slot held by a run in worktree A and a run of worktree B waiting for it
- **WHEN** `mix gatehouse.heavy status` runs
- **THEN** it lists B as first in the slot order, waiting on A's pid, with its wait in seconds

#### Scenario: a pre-compile waiter is listed {#gates/FR-086/S2}
- **GIVEN** every slot held and a run that took a pre-compile ticket
- **WHEN** the status runs
- **THEN** it lists that run under the pre-compile order with its place

#### Scenario: a dead waiter is named stale {#gates/FR-086/S3}
- **GIVEN** a waiter ticket whose pid has exited
- **WHEN** the status runs
- **THEN** the ticket is not listed as waiting and one line names it stale
