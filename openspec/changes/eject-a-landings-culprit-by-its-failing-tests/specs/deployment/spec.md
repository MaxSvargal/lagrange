## ADDED Requirements

### Requirement: `deployment/FR-1585` - a failed nightly whole proof names the landing that broke main

When the whole proof of `deployment/FR-295` fails with tests that failed alone, `lagrange-green` SHALL run only those tests on the first-parent commits between `green` and the tip, as a bisection over landings with one focused run per step, SHALL name the first commit where they fail and the train and entries that landed it, SHALL write that beside `lagrange-green-failed`, and SHALL file one repair item to the loop for that change holding the failing tests, the commit and the log. A test that passes on every commit since `green` SHALL be reported flaky and file no item. The search SHALL read `green` and never move it. No whole proof SHALL run per landing; the whole proof stays the nightly one and the idle-time ones on the check host.

#### Scenario: the second landing since green is named {#deployment/FR-1585/S1}
- **GIVEN** a tip three landings past `green` where the second landing breaks test `t`, and a nightly proof failing on `t` alone
- **WHEN** `lagrange-green` searches
- **THEN** it names the second landing with its train and entries, writes that beside `lagrange-green-failed`, and files one repair item

#### Scenario: a test green on every commit is flaky {#deployment/FR-1585/S2}
- **GIVEN** a nightly failure of `t` that passes on every first-parent commit since `green`
- **WHEN** `lagrange-green` searches
- **THEN** it reports `t` flaky and files no item

#### Scenario: the search stays above green {#deployment/FR-1585/S3}
- **GIVEN** a failing nightly proof and a `green` three landings below the tip
- **WHEN** the search runs
- **THEN** it tests no commit at or below `green` and `green` is unchanged
