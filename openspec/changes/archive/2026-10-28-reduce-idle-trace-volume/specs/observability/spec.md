## ADDED Requirements

### Requirement: `observability/FR-010` — a node at rest exports little, and nothing a person caused is sampled away

A query span faster than the configured threshold (default 10 ms) and
with no parent span SHALL NOT be exported; a slower or failed one SHALL
be. Optional tiers SHALL also drop fast `begin` and `commit` spans under
a parent, or every fast query span under a parent. The root span of a job
whose worker an Oban crontab runs more than once an hour SHALL be
exported for one trace id in N (default 20), carrying a `SampleRate`
attribute of N that its children carry too and that the export
allow-list lets through. Every other span SHALL follow its parent's
decision, and a span with no parent SHALL be exported.

#### Scenario: a fast parentless query is dropped, a slow or failed one kept {#observability/FR-010/S1}
- **WHEN** query spans with no parent arrive at 0.9 ms, at 10 ms, and at 0.9 ms with an error, under the default threshold, and at 0.9 ms under a 0.5 ms threshold
- **THEN** only the first is dropped

#### Scenario: the tiers drop transaction control, or every fast query, under a parent {#observability/FR-010/S2}
- **WHEN** fast `begin`, `commit` and `SELECT` spans and a slow query arrive under a sampled parent, once per tier
- **THEN** the default keeps all; the transaction tier drops `begin` and `commit` only; the all tier drops every fast one and keeps the slow one

#### Scenario: a sub-hourly cron job's root is kept one in N {#observability/FR-010/S3}
- **WHEN** roots of an every-minute, an every-15-minutes and a daily crontab worker, and of a worker on no crontab, arrive, and an every-minute worker's job runs under a parent
- **THEN** the sub-hourly roots are kept for about one trace id in 20 and carry `SampleRate` 20; the daily and non-cron roots are kept; the job under a parent follows the parent

#### Scenario: a kept root's weight reaches the backend {#observability/FR-010/S4}
- **WHEN** a kept sub-hourly root has a child, and that root is exported through the egress allow-list
- **THEN** the child carries `SampleRate` 20, a dropped root's child is dropped, and the exported root carries `SampleRate` 20
