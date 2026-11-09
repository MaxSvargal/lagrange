## ADDED Requirements

### Requirement: `testing/FR-1108` - under the agent actor tool output is a digest that keeps every failure whole, and the digest is balanced against reopened logs

When `Gatehouse.Actor.current()` is `:agent` (`GATEHOUSE_ACTOR=agent`,
which the loop sets), a gate run, a Gatehouse task, a git hook script
and a plain `mix test` SHALL print a digest: one line per step with its
outcome, each failed step's failures, and one line naming the full log's
path, with the full output written to that log. Warnings with the same
text, after line numbers and temporary paths are masked, SHALL print once
with a count, and only the `digest: [top:]` (default 3) most frequent
SHALL be printed, with one line counting the rest. A failure SHALL keep
its assertion diff, its stacktrace trimmed to the frames in the
application's own `lib/` and `test/` paths, the seed of the run, and the
file and line, and SHALL NOT be shortened by `digest: [bytes:]`.
`--verbose` or `GATEHOUSE_VERBOSE=1` SHALL restore the full output, an
actor other than `agent` SHALL be untouched, and `digest: [bytes: 0]`
SHALL turn the digest off. Where the failure report of
`report-every-failure-in-one-run` exists, the digest SHALL be rendered
from it and SHALL write no second file of failures. The weekly report
(`report-cost-speed-and-quality-each-week`) SHALL show `full_log_opens`
(an agent's read of a digest's log path, from the session ingest) and
`repair_rounds` per failure, and SHALL name the finding `digest too
terse` when either rises by more than `digest: [rise:]` (default 0.25)
between two consecutive weeks that each hold at least `route:
[min_sample:]` failures. The digest SHALL NOT drop an `environment:`
line.

#### Scenario: repeated warnings print once {#testing/FR-1108/S1}
- **GIVEN** a pre-push hook run under the agent actor whose output holds 20 identical `scr status` warnings and 2 others
- **WHEN** the hook prints
- **THEN** the output holds the repeated warning once with `x20`, the others by count, one line naming the full log, and fewer lines than the full output

#### Scenario: a failure keeps what repairs it {#testing/FR-1108/S2}
- **GIVEN** a failing ExUnit test whose stacktrace has frames in the application, in `deps/` and in OTP
- **WHEN** `mix test` runs under the agent actor
- **THEN** the output holds the assertion diff, the application's frames only, the seed, and the file and line, and a `digest: [bytes: 200]` does not shorten them

#### Scenario: only the top warnings are shown {#testing/FR-1108/S3}
- **GIVEN** five distinct warnings with counts 9, 7, 5, 3 and 1 and `top: 3`
- **WHEN** the digest prints
- **THEN** it shows the three most frequent with their counts and one line saying two more kinds are in the log

#### Scenario: verbose restores everything {#testing/FR-1108/S4}
- **GIVEN** the run of S1
- **WHEN** it runs again with `--verbose`
- **THEN** every warning line is printed, and with the actor `human` and no flag the output is the same as with `--verbose`

#### Scenario: the environment line survives {#testing/FR-1108/S5}
- **GIVEN** a gate run with an `environment` step and `digest: [bytes: 300]`
- **WHEN** the digest prints
- **THEN** it holds the step's `environment:` line with its kind and fix

#### Scenario: a digest that is too terse is named {#testing/FR-1108/S6}
- **GIVEN** two consecutive weeks of 10 failures each, with 2 full-log opens and 1.0 repair rounds per failure in the first, and 4 opens and 1.0 rounds in the second
- **WHEN** the weekly report is built
- **THEN** it shows both figures per week and names `digest too terse` for the opens, and with 2 and 2 opens it names nothing
