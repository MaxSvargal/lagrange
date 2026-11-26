## ADDED Requirements

### Requirement: `monitoring-console/FR-036` - the Roadmap draws the reported forecast as a dated plan with baseline and slip

The Roadmap SHALL place each change by the `forecast` its
`openspec.change` value reports and SHALL compute no start or end itself.
It SHALL group rows by repository and, in a repository, by stream, and
order a stream's rows by rung, then rank. A placed change SHALL be drawn
from its start to its end with a mark to its late end; an in-progress
change SHALL be filled up to now; a change with a baseline SHALL show the
baseline under its bar and its slip in days beside it, marked when the
slip passes the reported threshold. The time axis SHALL run from 14 days
before now to the latest late end. The chart header SHALL name the
forecast's computed time, its rate window and each stream's slots.

#### Scenario: a change starts where the forecast puts it {#monitoring-console/FR-036/S1}
- **GIVEN** reported change `c` of stream `gates` with forecast start 2026-12-02, end 2026-12-04, late end 2026-12-08, rung 0 and rank 3, and now 2026-11-26
- **WHEN** an operator opens Changes
- **THEN** `c` is drawn in the `gates` lane from 2026-12-02 to 2026-12-04 with a mark to 2026-12-08, not at now

#### Scenario: a slip is shown against the baseline {#monitoring-console/FR-036/S2}
- **GIVEN** change `a` with baseline end 2026-12-09, forecast end 2026-12-20, slip 11 days over a threshold of 7 and cause `scope`
- **WHEN** an operator opens Changes
- **THEN** the row shows the baseline bar ending 2026-12-09 and `+11 d` marked, and the tooltip names `scope`

### Requirement: `monitoring-console/FR-037` - the Roadmap shows the dependency ladder, the order and the finish dates

Each row SHALL show its rung and rank, and each dependency SHALL be drawn
as a link from the end of the dependency's bar to the start of the
dependent's, with the reported critical chain marked. Each stream SHALL
show its end and late end, each repository its end and late end, and
each reported milestone a mark at its end. A ladder view SHALL list the
rungs as columns with their changes in rank order and each change's end.

#### Scenario: the ladder and the finish of a stream {#monitoring-console/FR-037/S1}
- **GIVEN** a reported forecast where `d` (rung 1, rank 1) depends on `a` (rung 0, rank 2), both critical, stream `gates` ending 2026-12-21 (late 2027-01-04) and milestone `m1` ending 2026-12-21
- **WHEN** an operator opens Changes and then the ladder view
- **THEN** a critical link runs from the end of `a` to the start of `d`, the `gates` lane shows its finish on 2026-12-21 and late finish on 2027-01-04, `m1` is marked on 2026-12-21, and the ladder lists `a` under R0 and `d` under R1

### Requirement: `monitoring-console/FR-038` - the Roadmap names what it cannot place and never draws it at now

A change the forecast left unplaced SHALL be listed under the chart with
its reason, grouped by reason with counts, and SHALL NOT be drawn. A
repository with no reported `forecast.repo` subject SHALL read `forecast
not reported` and draw no bar. A held change SHALL be marked with its
hold, and a held forecast SHALL say since when in the header.

#### Scenario: an unplaced change is listed, not drawn {#monitoring-console/FR-038/S1}
- **GIVEN** reported change `e` with forecast reason `unknown_dependency 151` and change `f` with reason `no_tasks`
- **WHEN** an operator opens Changes
- **THEN** no bar is drawn for `e` or `f`, and the list under the chart reads `unknown_dependency 151: e` and `no_tasks: f`, in English and in Russian

#### Scenario: no forecast reported {#monitoring-console/FR-038/S2}
- **GIVEN** repository `resher` reporting changes but no `forecast.repo/resher`
- **WHEN** an operator opens Changes
- **THEN** the `resher` part reads `forecast not reported` and draws no bar
