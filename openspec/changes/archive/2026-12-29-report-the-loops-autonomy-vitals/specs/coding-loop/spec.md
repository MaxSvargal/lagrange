## ADDED Requirements

### Requirement: `coding-loop/FR-887` - `metrics --autonomy` prints the loop's autonomy vitals with their targets

`mix lagrange.loop metrics --autonomy [--days N] [--json]` SHALL print, per
repository and in total over the last N days (default 7): hand acts per
day; the longest and the current stretch with no hand act in hours;
stalled run hours per day by cause class; the share of closed asks and of
lifted holds the loop closed itself; and the median minutes to recover
after a host overload, a base divergence and a loop process death. Each
figure SHALL carry its target from the `vitals` loop settings and a `!`
when it misses it. `--json` SHALL give the same figures as one map per
repository and a total.

#### Scenario: hand acts and their longest gap {#coding-loop/FR-887/S1}
- **GIVEN** 3 `act` events by the orchestrator at 00:00, 01:00 and 10:00 of one day and none after, read at 12:00
- **WHEN** `metrics --autonomy --days 1` runs
- **THEN** it prints hand acts per day 3, longest stretch 9 h, current stretch 2 h, and `!` on hand acts per day under the default target 2

#### Scenario: the share closed by the loop {#coding-loop/FR-887/S2}
- **GIVEN** 4 closed asks, one closed with no `decided_surface` and three by a hand command, and 2 lifted holds, one lifted by `loop`
- **WHEN** `metrics --autonomy --json` runs
- **THEN** the total holds `asks_closed_by_loop` 0.25 and `holds_lifted_by_loop` 0.5

#### Scenario: stalled hours by class {#coding-loop/FR-887/S3}
- **GIVEN** one ask open 120 min whose reason says `the base main moved and conflicts` and one open 60 min whose reason matches no pattern
- **WHEN** `metrics --autonomy --json` runs
- **THEN** `stalled_run_h` holds `git/base sync` 2.0 and `other` 1.0
