## ADDED Requirements

### Requirement: `coding-loop/FR-1625` - a change may name its expected effect and when to check it

A change's `.openspec.yaml` MAY carry `effect:` with the keys `metric`, `op` (one of `<`, `<=`, `>`, `>=`), `value` (a number), `after` (a duration such as `2h`, at most `48h`) and `source` (`vitals:FIGURE`, `land_log:FIGURE` or `command:NAME`). `openspec.check` SHALL report an `effect` whose `metric` differs from the change's `metric:` line, whose `op` or `value` is not of the forms above, whose `after` is over 48 h, or whose `source` names a figure or command the platform does not declare (a `command:` source SHALL be declared under the host profile's `effect_commands:`).

#### Scenario: a valid effect passes {#coding-loop/FR-1625/S1}
- **GIVEN** a change with `metric: gate_minutes lower` and `effect: {metric: gate_minutes, op: "<", value: 30, after: "2h", source: "land_log:train_minutes"}`
- **WHEN** `openspec.check` runs
- **THEN** it reports nothing for the change

#### Scenario: a mismatched or undeclared effect is reported {#coding-loop/FR-1625/S2}
- **GIVEN** one change whose effect names metric `x` while its `metric:` line names `y`, and another whose source is `command:free_mem` with no such declared command, and a third with `after: "72h"`
- **WHEN** `openspec.check` runs
- **THEN** it reports each, naming the change and the key

### Requirement: `coding-loop/FR-1626` - the watch checks a landed change's effect at its due time and names a miss

When a change with an `effect` lands on the base, the watch SHALL record an `effect` plan entry due `after` past the landing's time. At the first tick at or after the due time it SHALL read the source once and SHALL write one `effect` row with the change, the expected `op value`, the value read and the outcome: `met` when the value read satisfies `op value`, `missed` when it does not, `unmeasured` with the reason when the source gives no value. `missed` and `unmeasured` SHALL open one inbox item `effect:CHANGE` for the orchestrator naming both values; `met` SHALL open none. An entry SHALL be checked once.

#### Scenario: a met effect is recorded and opens nothing {#coding-loop/FR-1626/S1}
- **GIVEN** a change landed at T with `effect: {op: "<", value: 30, after: "2h", source: "land_log:train_minutes"}` and a fake land log giving 25
- **WHEN** ticks run at T plus 1 h and T plus 2 h
- **THEN** the first tick writes nothing, the second writes one `effect` row `met` with 25, and no item opens

#### Scenario: a missed effect opens one item {#coding-loop/FR-1626/S2}
- **GIVEN** the change of S1 and a land log giving 41
- **WHEN** two ticks run after the due time
- **THEN** one `effect` row `missed` with 41 exists and one item `effect:CHANGE` names `< 30` and 41

#### Scenario: an unreadable source is unmeasured {#coding-loop/FR-1626/S3}
- **GIVEN** a change whose source command exits non-zero
- **WHEN** a tick runs after the due time
- **THEN** one row `unmeasured` names the exit, and one item opens
