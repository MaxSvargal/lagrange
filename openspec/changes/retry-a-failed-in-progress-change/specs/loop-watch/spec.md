## ADDED Requirements

### Requirement: `coding-loop/FR-2068` - a failed in-progress change is retried like an approved one

The watch SHALL read the failure head of an `in-progress` change whose newest code loop ended `failed` as `coding-loop/FR-665` reads an approved change's, and SHALL retry or park it by the same rules. A loop with a `prepared` event of `status: failed` SHALL be of class `transient` (`coding-loop/FR-570`).

#### Scenario: an in-progress change whose slot failed to prepare is retried {#coding-loop/FR-2068/S1}
- **GIVEN** an in-progress change whose only loop failed after a `prepared` event with `status: failed`
- **WHEN** the watch ticks, then ticks again 11 minutes later
- **THEN** the first tick starts nothing and its wait line reads `failed (transient); retries at`, and the second starts the change
