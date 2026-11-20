## ADDED Requirements

### Requirement: `testing/FR-1299` - a re-proof is admitted before whole runs

The heavy-run queue SHALL admit a queued ticket marked `reproof` before every queued ticket not so marked, first come, first served within each class, narrowing the order of `testing/FR-1239`. While a ticket not so marked waits, at most two `reproof` tickets in a row SHALL be admitted ahead of it. A `reproof` ticket SHALL take a seat as any other ticket does, and `mix gatehouse.heavy status` SHALL show its class.

#### Scenario: a re-proof goes before queued whole runs {#testing/FR-1299/S1}
- **GIVEN** every seat busy, and whole runs W1 and W2 queued in that order
- **WHEN** a `reproof` ticket R is enqueued and then a seat frees
- **THEN** R is admitted, W1 and W2 stay queued in their order, and `status` shows R's class as `reproof`

#### Scenario: whole runs are not starved {#testing/FR-1299/S2}
- **GIVEN** every seat busy, a whole run W queued, and `reproof` tickets R1, R2 and R3 queued after it
- **WHEN** seats free one at a time
- **THEN** the admission order is R1, R2, W, R3
