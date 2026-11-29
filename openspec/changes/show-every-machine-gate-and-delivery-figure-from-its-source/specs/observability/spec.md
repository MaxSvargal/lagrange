## ADDED Requirements

### Requirement: `observability/FR-043` - the machine agent samples network, CPU by state, page cache and uptime

The machine agent SHALL send, each sample, the network bytes per second received and sent since its last sample as `system.network.io` tagged by direction, the CPU busy share per state as `system.cpu.utilization` tagged by `system.cpu.state`, the memory in states `cached` and `buffered` as `system.memory.usage`, and the seconds since boot as `system.uptime`, and SHALL put its own version as `service.version` in each batch's resource. A figure it cannot read SHALL be left out of the sample, and a counter that went backwards SHALL send no rate for that sample.

#### Scenario: network is a rate per direction {#observability/FR-043/S1}
- **GIVEN** two samples 10 s apart whose received counter grew by 50000 bytes
- **WHEN** the agent builds the second sample
- **THEN** it holds `system.network.io` 5000 with direction `receive`

#### Scenario: a reset counter sends no rate {#observability/FR-043/S2}
- **GIVEN** a received counter lower than in the last sample
- **WHEN** the agent builds the sample
- **THEN** it holds no `system.network.io` for that direction and the other figures are sent

### Requirement: `observability/FR-044` - a gate step event carries its peak memory

A `gate_step` event of a step that ran SHALL carry the step's measured peak memory as `peak_mb`, in megabytes. A step that did not run SHALL carry none.

#### Scenario: a step's peak in megabytes {#observability/FR-044/S1}
- **GIVEN** a gate run whose compile step peaked at 734003200 bytes and whose credo step was cached
- **WHEN** its events are written
- **THEN** the compile `gate_step` carries `peak_mb` 700 and the credo one carries no `peak_mb`

### Requirement: `observability/FR-045` - the loop records each session's usage by model when it ends

When a loop agent session ends, the loop runner SHALL import that session's usage per model as `agent_usage` events, as `mix gatehouse.sessions` does, once per session.

#### Scenario: one session's usage is recorded once {#observability/FR-045/S1}
- **GIVEN** a recorded session file with 12 messages of one model
- **WHEN** the session ends and the runner's import runs twice
- **THEN** the events hold one `agent_usage` for that session and model, with 12 messages

### Requirement: `observability/FR-046` - a change's state carries its SCRs and rewritten tasks

The `openspec.change` value a loop host reports SHALL carry `scrs`, the number of SCR files the change holds, and `rewritten`, the task lines rewritten after the change started, counted as `verification/FR-1353` counts them.

#### Scenario: a change with two SCRs {#observability/FR-046/S1}
- **GIVEN** a change with two files under `scr/` and one task line reworded after its first `lane_started`
- **WHEN** the state reporter reports
- **THEN** its `openspec.change` value reads `scrs` 2 and `rewritten` 1
