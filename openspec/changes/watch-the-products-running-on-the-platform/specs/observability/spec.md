## ADDED Requirements

### Requirement: `observability/FR-033` - a product node reports its runtime to the console

A node with an observe URL and token SHALL send each finished minute of its rollups as OTLP metrics, histogram buckets included, and SHALL send its VM gauges every 10 s. The gauges are: memory by type, process, port, atom and ETS counts against their limits, run queues, scheduler utilisation, reductions, garbage collections and IO. Every batch SHALL carry `service.name`, `service.instance.id` (the node name), `deployment.environment` and `service.version` (the release revision). A node with no observe URL SHALL start no reporter part. An outage SHALL be buffered and sent in order after it ends, as the machine agent does (`observability/FR-016`). A node at rest SHALL send at most 64 KB of payload a minute.

#### Scenario: a node's minute reaches the console with its identity {#observability/FR-033/S1}
- **GIVEN** a node of service `resher` on `staging`, release `abc123`, with an observe URL and an enrolled token
- **WHEN** a minute with 40 requests to one route ends
- **THEN** the console's ingest holds that minute's route duration histogram with count 40, and VM gauges at most 10 s apart, all under `service.name` `resher`, the node's name, `staging` and `abc123`

#### Scenario: a node with no observe URL reports nothing {#observability/FR-033/S2}
- **GIVEN** a node with `LAGRANGE_OBSERVE_URL` unset
- **WHEN** it runs for a minute
- **THEN** no reporter, log handler, span aggregator or database sampler is started and no request is made

#### Scenario: an idle node stays under its payload bound {#observability/FR-033/S3}
- **GIVEN** a node serving no requests and running no jobs
- **WHEN** it reports for 5 minutes
- **THEN** the bytes it sent are at most 5 × 64 KB

### Requirement: `observability/FR-034` - a node reports its hottest processes and every supervision event

Each minute a reporting node SHALL report the 10 processes with the most memory, the 10 with the most reductions since the last minute and the 10 with the longest mailboxes. Each is named by its registered name, else its label, else its initial call, and carries its current function. The node SHALL report the VM's long-GC (100 ms and over), long-schedule (100 ms and over), large-heap and busy-port monitor events. It SHALL also report each supervisor child restart and each crash, naming the supervisor, the child id and the reason's class. No report SHALL hold a message, a process state or a crash's arguments. A kind of event over 10 in a minute SHALL send the first 10 and a count of the rest.

#### Scenario: a growing mailbox is in the minute's top list {#observability/FR-034/S1}
- **GIVEN** a GenServer registered as `Resher.Mailer` that receives 5000 messages and handles none
- **WHEN** the minute is reported
- **THEN** the mailbox top list holds `Resher.Mailer` with a length of at least 5000 and no message content

#### Scenario: a restart names its supervisor and child {#observability/FR-034/S2}
- **GIVEN** a child `:worker_a` of supervisor `Demo.Sup` that raises `ArgumentError` 3 times
- **WHEN** the events are sent
- **THEN** there are 3 restart events naming `Demo.Sup`, `:worker_a` and `ArgumentError`, with no arguments of the failed call

#### Scenario: a storm of monitor events is capped and counted {#observability/FR-034/S3}
- **GIVEN** 50 long-GC events in one minute
- **WHEN** the minute is reported
- **THEN** 10 events are sent whole with a count of 40 more

### Requirement: `observability/FR-035` - warnings and errors are forwarded once per fingerprint burst, and every log line is counted

A reporting node SHALL forward each log record at or above its forward level as an OTLP log record. The forward level defaults to `warning` and is set by `LAGRANGE_OBSERVE_LOG_LEVEL`. Each forwarded record carries its level, module, function, line, node, trace and span id, request id and fingerprint. The fingerprint is the message with numbers, ids, quoted values and hex runs replaced, together with the module, or the exception's module and top frame for a crash. A forwarded body SHALL be cut at 2 KB. Emails, bearer tokens and runs of 13 to 19 digits SHALL be replaced before it leaves the node, then the product's own redactor SHALL run. A crash SHALL carry its exception module and its top 20 stack frames. A fingerprint SHALL send its first 20 records of a minute whole and count the rest. Every record at every level SHALL be counted per fingerprint and level, by records and bytes, whether forwarded or not.

#### Scenario: a burst of one warning is sent whole 20 times and counted {#observability/FR-035/S1}
- **WHEN** a node logs `payment 1234 failed for order 98` and 99 more of that shape with other numbers in one minute
- **THEN** 20 log records with one fingerprint are forwarded, and the minute's count for that fingerprint reads 100 records

#### Scenario: an info line is counted but not forwarded {#observability/FR-035/S2}
- **WHEN** a node at the default forward level logs 500 `info` lines of one shape
- **THEN** no log record is forwarded, and the count reads 500 records with their bytes at level `info`

#### Scenario: a secret never leaves the node {#observability/FR-035/S3}
- **WHEN** a warning holds `anna@example.com`, `Bearer eyJabc.def` and `4111111111111111`
- **THEN** the forwarded body holds none of them

#### Scenario: a crash carries its exception and frames {#observability/FR-035/S4}
- **WHEN** a request process raises `KeyError` 30 frames deep
- **THEN** its record carries `KeyError`, 20 frames and the request's trace id, and its fingerprint is `KeyError` with the top frame

### Requirement: `observability/FR-036` - every span is counted before sampling, and the slowest travel as exemplars

A reporting node SHALL count every finished span per name, before the export sampler of `observability/FR-010` drops any. Each minute it reports per name the count, the errors, a duration histogram and the self time (duration minus the time of its direct children). Each minute it SHALL also send as exemplars the 3 slowest spans of each name and every failed root span, at most 20 failed ones. Each exemplar carries its trace id, its allow-listed attributes and its child spans by name, start offset and duration, at most 100 of them.

#### Scenario: a dropped fast query is still counted {#observability/FR-036/S1}
- **GIVEN** 1000 parentless queries of 1 ms, which `observability/FR-010` drops
- **WHEN** the minute is reported
- **THEN** the query span's count reads 1000 with its histogram, and no query span is exported

#### Scenario: the slow request travels with its children {#observability/FR-036/S2}
- **GIVEN** 50 requests to one route, the slowest at 900 ms with 12 query spans under it
- **WHEN** the minute is reported
- **THEN** the route's 3 slowest spans travel as exemplars, the first at 900 ms with its 12 children, and the route's self time excludes those children

### Requirement: `observability/FR-037` - one node per cluster samples its database each minute

Each minute exactly one node of a service's cluster SHALL sample its repo's Postgres database:
- connections by state against `max_connections`, and the longest open transaction's age;
- waiting locks, commits, rollbacks, deadlocks, temporary bytes and the cache hit ratio;
- the database's size, and the 10 largest tables with their live and dead rows;
- when `pg_stat_statements` is installed, the 20 statements with the most total time, with calls, mean time and rows, by normalised text without parameters.

Every node SHALL report its own pool's queue time and size. The sample SHALL use read-only queries and a statement timeout of 2 s. A sample that times out SHALL be reported as skipped, not retried in the same minute.

#### Scenario: a cluster of three reports its database once {#observability/FR-037/S1}
- **GIVEN** three nodes of one service on one database
- **WHEN** a minute passes
- **THEN** one database sample of that minute arrives, and three pool samples

#### Scenario: a database without pg_stat_statements still reports {#observability/FR-037/S2}
- **GIVEN** a database where `pg_stat_statements` is not installed
- **WHEN** the sample runs
- **THEN** connections, locks, ratios and sizes are reported, and statements are marked `unavailable`

### Requirement: `observability/FR-038` - errors are folded into issues by fingerprint

The ingest SHALL fold every forwarded record at `error` or above into one issue per service and fingerprint. Each issue keeps its first and last seen times, its count per hour, the nodes and releases it was seen on, the first release, and its latest record whole. An issue SHALL be kept 90 days after it was last seen. The ingest SHALL accept OTLP `traces` batches for exemplars, under the same token and size rules as metrics and logs.

#### Scenario: repeated errors are one issue with a count {#observability/FR-038/S1}
- **WHEN** two nodes of `resher` forward 7 errors of one fingerprint over two hours, on releases `abc` and `def`
- **THEN** there is one issue with count 7, both nodes, both releases, first release `abc` and the latest record

#### Scenario: a fingerprint first seen on a new release is new on it {#observability/FR-038/S2}
- **GIVEN** an issue last seen 100 days ago
- **WHEN** the fold runs, then the same fingerprint arrives again
- **THEN** the old issue is gone, and a new issue opens with the current release as its first
