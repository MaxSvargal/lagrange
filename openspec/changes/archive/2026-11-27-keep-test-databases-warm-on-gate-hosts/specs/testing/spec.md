## ADDED Requirements

### Requirement: `testing/FR-1498` - test database servers stay warm on a gate host

The shared test server SHALL stop itself after `LAGRANGE_TEST_PG_IDLE_MINUTES`
minutes with no client, 30 when unset, and SHALL NOT stop itself when it is
`0`; the `loop_host` role SHALL set `0` for loop accounts. A run that ends
with a server of its own SHALL drop its run databases and return the server
to the account's pool with its templates kept, and a run that needs a server
of its own SHALL take a free pooled server of the same size before starting
one. Two runs SHALL NOT hold one pooled server at once. A pooled server
unused for 30 minutes SHALL be removed.

#### Scenario: the next own-server run reuses the pooled server and its template {#testing/FR-1498/S1}
- **GIVEN** a run with `own: true` that ended and returned its server to the pool
- **WHEN** a second run with `own: true` and the same template starts
- **THEN** it connects to the same server, starts no container, and builds no template

#### Scenario: idle minutes of 0 keep the shared server up {#testing/FR-1498/S2}
- **GIVEN** `LAGRANGE_TEST_PG_IDLE_MINUTES=0`
- **WHEN** the shared server starts
- **THEN** its entrypoint runs no idle watch
