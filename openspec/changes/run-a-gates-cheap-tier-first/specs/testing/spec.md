## ADDED Requirements

### Requirement: `testing/FR-1292` - a red in the cheap tier stops the gate before its other steps

A gate step MAY declare `tier: :cheap`. Within one gate run, every step
that does not declare it SHALL need every cheap step of the run, beside the
steps it already needs. When a cheap step ends `:failed` or
`:environment`, every cheap step SHALL still run and report its findings,
every other step SHALL end skipped naming the cheap steps that failed, and
the run SHALL exit non-zero. A cheap step that ends `:ok`, `:unaffected`
or `:earlier` SHALL hold back no step. With `GATEHOUSE_TIERS=off` the run
SHALL add no `needs`. `mix gatehouse.table` SHALL print each step's tier,
and SHALL warn naming a cheap step whose median over its last 20 ledger
rows exceeds 45 s.

#### Scenario: a cheap red skips the slow steps and reports every cheap finding {#testing/FR-1292/S1}
- **GIVEN** a gate of cheap steps `a` (fails with two findings) and `b` (fails with one finding) and a step `slow` with no tier that writes a start marker and would sleep 30 s
- **WHEN** the gate runs
- **THEN** `slow` never starts (no start marker), the run ends without waiting for it, it reports the three findings of `a` and `b`, reports `slow` as skipped naming `a` and `b`, and exits non-zero

#### Scenario: a green cheap tier lets the other steps run {#testing/FR-1292/S2}
- **GIVEN** the gate of S1 with `a` and `b` passing and `b` unaffected by the diff
- **WHEN** the gate runs
- **THEN** `slow` runs after `a` has ended and its result is the one it returns

#### Scenario: the switch turns the barrier off {#testing/FR-1292/S3}
- **GIVEN** the gate of S1 with `GATEHOUSE_TIERS=off`
- **WHEN** the gate runs
- **THEN** `slow` runs beside `a` and `b`, and the run reports the failures of `a` and `b` and the result of `slow`

#### Scenario: a cheap step that grew is named {#testing/FR-1292/S4}
- **GIVEN** a ledger whose last 20 rows for the cheap step `a` have a median of 60 s
- **WHEN** `mix gatehouse.table` runs
- **THEN** it prints `a` with tier `cheap` and a warning naming `a`, its median and the 45 s bound

### Requirement: `testing/FR-1293` - the steps of one gate run read each file once

Within one gate run, the steps that run in the gate's VM SHALL share one
memo of the files they read: the listing of `testing/FR-1055`, each file's
bytes and its content hash. A file SHALL be read from disk at most once per
run, whichever steps ask for it, and each step SHALL report the findings it
reports when it reads the files itself. The memo SHALL be dropped when the
run ends.

#### Scenario: four scanners read a file once {#testing/FR-1293/S1}
- **GIVEN** a fixture repository of three packages and a file reader that counts its reads per path
- **WHEN** `source_rules`, `text`, `dead_paths` and `prompt_names` run side by side in one gate run
- **THEN** each listed file is read at most once, and each step's findings equal the findings it reports when run alone

#### Scenario: a second run reads again {#testing/FR-1293/S2}
- **GIVEN** the fixture of S1 after one gate run, with one file then changed on disk
- **WHEN** the gate runs again
- **THEN** the changed file is read again and its new findings are reported
