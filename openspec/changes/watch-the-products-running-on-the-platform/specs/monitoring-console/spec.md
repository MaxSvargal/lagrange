## ADDED Requirements

### Requirement: `monitoring-console/FR-014` - the Apps page shows every product cluster, the unhealthy first

The Apps page SHALL show one card per service and environment. Each card holds:
- its nodes online against the nodes seen in the last day, and its release;
- requests a second, error share and p95 latency;
- failed jobs a minute;
- database connections used against the maximum;
- open issues, and warnings a minute.

Each figure SHALL carry a sparkline of the last hour. A card SHALL read `failing`, `degraded` or `healthy` by the problems of `monitoring-console/FR-020`, and failing cards SHALL come first, then degraded ones, each ordered by name. A service whose nodes all stopped reporting SHALL read `silent` with the time it was last heard.

#### Scenario: a failing product is first {#monitoring-console/FR-014/S1}
- **GIVEN** service `lagrange-console` healthy and `resher` with an error share of 12% in the last 5 minutes
- **WHEN** an operator opens Apps
- **THEN** `resher` is first and reads `failing`, with its error share and the problem that flags it

#### Scenario: a silent product is not hidden {#monitoring-console/FR-014/S2}
- **GIVEN** service `resher` whose two nodes last reported 20 minutes ago
- **WHEN** an operator opens Apps
- **THEN** its card reads `silent` and the time it was last heard

### Requirement: `monitoring-console/FR-015` - a node's page shows its BEAM, processes, supervision and jobs

The node page, addressable per service and node, SHALL show over the chosen range:
- memory by type;
- process, port, atom and ETS counts against their limits;
- run queues and scheduler utilisation;
- reductions and garbage collection.

It SHALL show the latest top process lists, each process with its name and current function. It SHALL show a timeline of supervisor restarts, crashes and monitor events, with their capped counts. It SHALL show the jobs by queue and worker: completed, failed, discarded, snoozed, duration and wait.

#### Scenario: an atom count near its limit is marked {#monitoring-console/FR-015/S1}
- **GIVEN** a node reporting 900,000 atoms of a 1,048,576 limit
- **WHEN** an operator opens its page
- **THEN** the atom panel reads 86% of the limit, marked as a problem

#### Scenario: restarts of one child line up on the timeline {#monitoring-console/FR-015/S2}
- **GIVEN** 3 restarts of `:worker_a` under `Demo.Sup` within a minute
- **WHEN** an operator opens the node's page
- **THEN** the timeline shows the 3 restarts at their times, naming the supervisor, the child and `ArgumentError`

### Requirement: `monitoring-console/FR-016` - the Hot paths page ranks where the time goes

The Hot paths page SHALL list span names of a service for the chosen range, ranked by total self time. Each row shows its share of all self time, rate, error share and p50, p95 and p99. A span name's page SHALL show its percentiles over time with release changes marked, and its exemplars as waterfalls of their child spans.

#### Scenario: a query called inside a loop rises to the top {#monitoring-console/FR-016/S1}
- **GIVEN** a route at 40 ms whose self time is low, and one query name called 30 times inside each request
- **WHEN** an operator opens Hot paths
- **THEN** that query name ranks above the route by self time, with its share

#### Scenario: a release that slowed a path is visible {#monitoring-console/FR-016/S2}
- **GIVEN** a span name at p95 80 ms on release `abc` and 240 ms after release `def`
- **WHEN** an operator opens that span name
- **THEN** the percentile chart marks the release change, and the p95 steps from 80 to 240 ms

### Requirement: `monitoring-console/FR-017` - the Database page shows each database's load, locks and top statements

The Database page SHALL show, per database and range:
- connections by state against the maximum;
- each node's pool queue time;
- the longest transaction and waiting locks;
- commits, rollbacks and deadlocks, and the cache hit ratio;
- size growth, and the largest tables with their dead-row share;
- the top statements by total time, with calls, mean time and rows.

A missing `pg_stat_statements` SHALL be named, not shown as empty.

#### Scenario: a long transaction is called out {#monitoring-console/FR-017/S1}
- **GIVEN** a database whose longest open transaction is 25 minutes old
- **WHEN** an operator opens Database
- **THEN** the page shows its age marked as a problem

#### Scenario: no statements extension is named {#monitoring-console/FR-017/S2}
- **GIVEN** samples marking statements `unavailable`
- **WHEN** an operator opens Database
- **THEN** the statements panel says `pg_stat_statements` is not installed

### Requirement: `monitoring-console/FR-018` - Errors lists issues, and Logs searches forwarded records

The Errors page SHALL list the issues of the chosen services, by last seen. Each issue shows its count and hourly trend, first and last seen, nodes, first release and a `new` mark when it was first seen in the last 24 hours. An issue's page shows its latest record with its frames and its trace id. The Logs page SHALL page through forwarded records, newest first. It filters by service, node, level, module, fingerprint, trace id and text, and a record links to its issue and its trace's exemplar when there is one.

#### Scenario: a new issue is marked {#monitoring-console/FR-018/S1}
- **GIVEN** an issue first seen 2 hours ago and one first seen 3 days ago
- **WHEN** an operator opens Errors
- **THEN** only the first carries `new`

#### Scenario: logs filter by trace {#monitoring-console/FR-018/S2}
- **GIVEN** 3 records of trace `t1` among 500
- **WHEN** an operator filters Logs by `t1`
- **THEN** the 3 records are listed, oldest at the bottom

### Requirement: `monitoring-console/FR-019` - the Log volume page shows which lines cost the most

The Log volume page SHALL rank fingerprints of the chosen services and range by bytes. Each row shows its level, module, records a minute, bytes a day, its share of all bytes and a sample. Totals SHALL be shown by level and by module. A fingerprint at `debug` or `info` holding over 10% of the bytes SHALL be marked `noisy`.

#### Scenario: a chatty info line is marked noisy {#monitoring-console/FR-019/S1}
- **GIVEN** one `info` fingerprint holding 60% of a service's log bytes in the range
- **WHEN** an operator opens Log volume
- **THEN** it is first, reads 60%, and carries `noisy`

### Requirement: `monitoring-console/FR-020` - Problems names what is wrong by fixed rules, with its evidence

The console SHALL evaluate a fixed rule set each minute over the reported figures. It SHALL list every firing rule as a problem, with its service, node or database, since when it fires, its value, its threshold and a link to the page that shows the evidence. The rules are those of `design.md` D7: error share, latency regression against the previous 7 days, a node silent, memory near its limit, atom, process or port counts over 80% of their limit, a mailbox over 10,000, a restart storm, a new issue, pool queue time, the longest transaction, deadlocks, a database near its connection limit and a noisy log line. A problem SHALL clear when its rule stops firing for 5 minutes. The Overview and the Apps page SHALL show the open problems' count by severity. The console SHALL offer no action on a problem.

#### Scenario: a restart storm is a problem that clears {#monitoring-console/FR-020/S1}
- **GIVEN** 12 restarts of one child within 5 minutes, then none for 6 minutes
- **WHEN** the rules run each minute
- **THEN** a restart-storm problem naming the supervisor and child opens with a link to the node page, and closes after 5 quiet minutes

#### Scenario: a latency regression names its baseline {#monitoring-console/FR-020/S2}
- **GIVEN** a route whose p95 over the last 15 minutes is 3 times its p95 at the same hours of the previous 7 days, with at least 100 requests
- **WHEN** the rules run
- **THEN** a regression problem shows both values and links to the route's Hot paths page

#### Scenario: no problem page offers an action {#monitoring-console/FR-020/S3}
- **WHEN** an operator opens Problems with open problems
- **THEN** the page holds no button or form that changes a product or host
