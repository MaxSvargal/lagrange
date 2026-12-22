## ADDED Requirements

### Requirement: `coding-loop/FR-12242` - gate runs that keep failing for one reason are one alert

A gate run whose build broke in a dependency or whose dependencies do not match the lock, with no test run, SHALL be class `harness` with cause `cold-build`. Each red `gate_run` event SHALL record its `first_error`, a `signature` of its cause and that error with paths, hex runs and digits replaced, and `outside`: true for class `harness`, and for any other class when its findings name no file the change touched. A dependency that did not compile SHALL be signed by the dependency's name.

The health pass (`coding-loop/FR-1616`) SHALL find `gate:repeat:REPO` when, since the repository's last green gate run and within 7 days, 3 finished reds in a row of at least 2 changes share one signature and lie outside. A run the gate capped before it started is not finished. The finding SHALL name the count, the signature, the first error, the changes and the seats, with the first run's log as its evidence. It SHALL be one alert item of `coding-loop/FR-1617`, stay open through later reds and close on the next green run.

#### Scenario: a build that broke before any step {#coding-loop/FR-12242/S1}
- **GIVEN** a gate log that ends in `Could not compile dependency :yamerl`, and one that ends in a lock mismatch, each recorded with every step as failing
- **WHEN** the run is classed
- **THEN** its class is `harness` and its cause is `cold-build`

#### Scenario: one broken dependency has one signature {#coding-loop/FR-12242/S2}
- **GIVEN** two logs of one broken dependency whose compiler names different files first, and a lock mismatch log
- **WHEN** their first errors are signed
- **THEN** the first two signatures are equal, the third differs, and the first error is the compiler's first line

#### Scenario: a lint red in the change's own file {#coding-loop/FR-12242/S3}
- **GIVEN** a `format` red whose finding names `lib/a.ex`
- **WHEN** it is signed for a change that touched `lib/a.ex`, and for one that touched only `lib/b.ex`
- **THEN** it lies outside only for the second

#### Scenario: three alike are one alert until a green run {#coding-loop/FR-12242/S4}
- **GIVEN** three reds in a row with one signature, two of change `a` and one of change `b`
- **WHEN** the health pass runs, runs again after a red with another signature, and again after a green run
- **THEN** one alert names the signature, the count, both changes, the first log and the seats, stays the one open alert, and is closed by the third pass

#### Scenario: fewer than three alike of two changes {#coding-loop/FR-12242/S5}
- **GIVEN** two reds alike; two alike with a capped run; three alike with a green run between; or three alike of one change
- **WHEN** the health pass runs
- **THEN** it finds no `gate:repeat:`

#### Scenario: lint reds count only outside their changes {#coding-loop/FR-12242/S6}
- **GIVEN** three `lint` reds of three changes with one signature, each in a file of its change, then three that lie outside
- **WHEN** the health pass runs after each three
- **THEN** only the second three are an alert

#### Scenario: from the gate log to the alert {#coding-loop/FR-12242/S7}
- **GIVEN** two changes whose every gate run prints the log of a broken dependency
- **WHEN** the loop runs both and the health pass runs
- **THEN** each change took one coder turn, its first, and one alert to the orchestrator names the first error and both changes
