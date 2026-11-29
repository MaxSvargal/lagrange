## Context

Run counts are set per test today. The gate knows its tier (precommit, prepush, nightly) but the tests do not read it.

## Decisions

- A kit helper reads the tier from the gate environment and returns the run count for a check that touches the database.
- The deadline is a work budget (cases and queries), converted to time by the host speed measure of `judge-tests-by-work-not-host-speed`.
- A check that pins its own count must give a reason string, which the testing lint reads.
