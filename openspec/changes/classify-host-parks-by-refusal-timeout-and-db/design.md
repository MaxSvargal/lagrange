## Context

`coding-loop/FR-715` reads cause `host` from a recorded cause or from load per core over `load_per_core`. A gate refused for load, a timeout, a database connection error and a missing seat are written as the reason of the park and carry no load figure.

## Decisions

- **D1. Classify by the recorded reason.** One function maps a park's reason to a class: `refused_for_load`, `gate_timeout_overload`, `db_connections`, `no_seat`. A match gives cause `host` with that class. A timeout reads as host only while the host load per core is over `load_per_core`, so a timeout on a calm host stays an own park.
- **D2. Classes are counted separately.** The host item keeps one count per class, so a repeat updates the item and does not open another.

## Risks

- A reason text that changes breaks the match: the tests build each reason from the same constants the runner writes.
