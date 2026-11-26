## ADDED Requirements

### Requirement: `verification/FR-1419` - every landed task counts toward its stream's delivery rate

`mix gatehouse.openspec.rate` SHALL read the base's first-parent history
over the last `--days` days, 28 by default, and count each `Change:` and
`Task:` pair once, whatever wrote the commit, less the pairs a revert in
the window takes back. It SHALL attribute each pair to the `stream:` of its
change, read from the archive for an archived change, and to `none` when
the change has none. Per repository and per stream it SHALL print the tasks
landed in each week of the window, the median and the 20th-percentile
weekly count, the median number of changes landing a task on the same
day, the open tasks of approved and in-progress changes, the share of
counted pairs a loop turn names, and the number of commits that tick a
task with no trailer. A stream with fewer than 10 counted tasks SHALL be
marked `thin`. `--json` SHALL print the same figures as one object.

#### Scenario: lane and loop ticks count alike {#verification/FR-1419/S1}
- **GIVEN** a repository whose base holds, in the last 28 days, three lane commits ticking tasks of change `a` (stream `gates`), two loop commits ticking tasks of `a`, and one commit ticking a task of `b` (stream `loop`)
- **WHEN** `mix gatehouse.openspec.rate --json` runs
- **THEN** stream `gates` counts 5 tasks and stream `loop` 1, and the share named by a loop turn reads 2 of 5 for `gates`

#### Scenario: an archived change keeps its stream {#verification/FR-1419/S2}
- **GIVEN** change `c` of stream `runtime` archived after two of its tasks landed in the window
- **WHEN** the rate runs
- **THEN** stream `runtime` counts the 2 tasks

#### Scenario: a thin stream and a reverted tick {#verification/FR-1419/S3}
- **GIVEN** stream `accounts` with 4 landed tasks in the window, one of them reverted later in the window
- **WHEN** the rate runs
- **THEN** `accounts` counts 3 tasks and is marked `thin`
