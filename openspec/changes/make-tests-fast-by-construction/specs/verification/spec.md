## ADDED Requirements

### Requirement: `verification/FR-1150` - the weekly report lists the slowest tests, and a file over its row for a week becomes a speed-up draft

`mix gatehouse.metrics` (`verification/FR-1134`) SHALL list, for the week it
reports, the ten test files with the largest total run time, each with its
median, its budget (`testing/FR-1102`), the number of runs and its share of
the week's test time. A test file whose median was over its budget in every
week of the last two, or in every run of one week with at least five runs,
SHALL append one row with source `slow` and the signature `slow:<path>` to
the lesson journal of `learn-from-each-incident`, with its cost in minutes
set to the median's excess over the budget times the week's runs. A file
SHALL NOT append a second `slow` row for the same week. A `slow` row SHALL
be promoted by the same rule as any other, and the draft it prints SHALL
name the file, its median and budget, and the four helpers of
`testing/FR-1098` to `FR-1101`. The drafts per week SHALL stay at the cap
of `learn-from-each-incident`, whatever the sources.

#### Scenario: the list {#verification/FR-1150/S1}
- **GIVEN** a fixture week with twelve test files and recorded durations
- **WHEN** `mix gatehouse.metrics` runs
- **THEN** it lists ten files in order of total run time, each with median, budget, runs and share

#### Scenario: a file over its row all week {#verification/FR-1150/S2}
- **GIVEN** a file with a budget of 2000 and six runs in the week, each over it
- **WHEN** the report runs
- **THEN** the journal gains one `slow:` row for it, with a cost of the excess times six runs in minutes

#### Scenario: the same week twice {#verification/FR-1150/S3}
- **GIVEN** the file of S2 and a second report run for the same week
- **WHEN** the report runs again
- **THEN** the journal holds one `slow` row for that file and that week

#### Scenario: a file back under its row {#verification/FR-1150/S4}
- **GIVEN** a file that was over its budget last week and under it this week
- **WHEN** the report runs
- **THEN** it appends no `slow` row for it

#### Scenario: the cap holds {#verification/FR-1150/S5}
- **GIVEN** three files promoted in one week and two drafts already printed for other sources
- **WHEN** the lessons command prints drafts
- **THEN** it prints none for the `slow` rows and lists them as waiting for next week

#### Scenario: a draft carries the way out {#verification/FR-1150/S6}
- **GIVEN** a promoted `slow` row
- **WHEN** the lessons command prints its draft
- **THEN** the draft names the file, its median and budget, and `Within.until/2`, `Fixtures.once/2`, `async: true` and `Converged`
