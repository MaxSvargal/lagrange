## MODIFIED Requirements

### Requirement: `observability/FR-016` - one agent per machine samples the host and forwards the gate events

`mix lagrange.observe.agent` SHALL send, on every interval (10 s by default), the host's CPU utilization in total and per mode (`system.cpu.mode.utilization` by `cpu.mode`), load average over its core count for 1, 5 and 15 minutes, memory in use, available, in total (`system.memory.limit`) and in the page cache (`system.memory.page_cache`), the usage of each configured filesystem and, where it runs in a BEAM node, that node's run queue and process count (`lagrange.beam.processes`), on Linux and on macOS, and on Linux the network bytes received and transmitted over every interface but `lo` (`system.network.io` by `network.io.direction`) and the uptime (`system.uptime`). A reading the system does not give SHALL be left out. Every batch SHALL carry `service.version`, the agent's version. It SHALL forward each new row of the repository's `gatehouse/events.jsonl` as an OTLP log record. While the platform is unreachable it SHALL keep unsent batches on disk up to a bounded size, dropping the oldest past it, and SHALL send them oldest first once it is reachable.

#### Scenario: the agent reports a macOS host {#observability/FR-016/S1}
- **GIVEN** the agent on macOS with one configured filesystem `/`
- **WHEN** one interval passes
- **THEN** one batch holds `system.cpu.utilization`, `system.cpu.load_average.1m` divided by the core count, `system.memory.usage` and `system.filesystem.usage` for `/`

#### Scenario: an outage is sent after it ends, in order {#observability/FR-016/S2}
- **GIVEN** the platform unreachable for 6 intervals and a buffer that holds 4 batches
- **WHEN** it becomes reachable
- **THEN** the agent sends the last 4 batches oldest first and records one `lagrange.agent.dropped_batches` of 2

#### Scenario: a forwarded event is not sent twice {#observability/FR-016/S3}
- **GIVEN** 3 rows forwarded from `gatehouse/events.jsonl`
- **WHEN** the agent restarts and a fourth row is appended
- **THEN** only the fourth row is sent

#### Scenario: the agent reports the host's wider readings {#observability/FR-016/S4}
- **GIVEN** a `/proc/net/dev` with `lo`, `eth0` (1000 bytes in, 2000 out) and `wlan0` (500 in, 700 out), and a `/proc/uptime` of `12345.67 54321.00`
- **WHEN** one sample is taken
- **THEN** it holds `system.cpu.load_average.5m` and `system.cpu.load_average.15m` divided by the core count, `system.cpu.mode.utilization` per mode as a share from 0 to 1, `system.memory.limit`, `lagrange.beam.processes`, `system.network.io` of 1500 `receive` and 2700 `transmit`, `system.uptime` of 12345.67 and the resource attribute `service.version`
