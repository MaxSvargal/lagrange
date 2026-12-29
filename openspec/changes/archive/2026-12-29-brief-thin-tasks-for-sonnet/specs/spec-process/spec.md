## ADDED Requirements

### Requirement: `verification/FR-9146` - a thin task is a readiness warning

`Gatehouse.OpenSpec.Ready` SHALL warn, naming the change and the task, for each open task that carries no `{no-behavior:}` marker, is not tiered `gate` or `mechanical`, and whose text, its indented lines included, names no file path or no scenario id by the patterns of `verification/FR-9145`. The warning SHALL say which of the two is missing and SHALL be reported where the `{tokens: N}` warning is. It SHALL NOT refuse approval, a check or a pick.

#### Scenario: a task without a scenario id is warned {#verification/FR-9146/S1}
- **GIVEN** a change whose task 1.1 names `packages/lagrange_loop/lib/lagrange/loop/runner.ex` and no scenario id, task 1.2 names a file and `coding-loop/FR-2157/S1` on an indented line, and task 1.3 is `{tier: mechanical}` with neither
- **WHEN** readiness runs
- **THEN** it warns for 1.1 naming the missing scenario id, and nothing for 1.2 or 1.3

#### Scenario: a no-behaviour task is not warned {#verification/FR-9146/S2}
- **GIVEN** a task carrying `{no-behavior: docs only}` that names no file and no scenario
- **WHEN** readiness runs
- **THEN** it reports no thin-task warning for that task
