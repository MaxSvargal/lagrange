## ADDED Requirements

### Requirement: `testing/FR-300` — deprecations expire

Every `@deprecated` attribute SHALL name a replacement and a removal date.
The gate SHALL report each deprecation past its date and one without a
date, and the prepush gate SHALL fail on a deprecation more than 30 days
past its date.

#### Scenario: an expired deprecation is reported {#testing/FR-300/S1}
- **WHEN** a function's `@deprecated` date has passed
- **THEN** the step reports the function and its date

#### Scenario: a dateless deprecation is reported {#testing/FR-300/S2}
- **WHEN** a `@deprecated` has no removal date
- **THEN** the step reports it
