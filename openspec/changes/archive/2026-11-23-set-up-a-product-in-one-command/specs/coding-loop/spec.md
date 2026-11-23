## ADDED Requirements

### Requirement: `coding-loop/FR-758` - the loop runs on a Postgres of its own

`lagrange_loop` SHALL ship a compose file with one Postgres service, bound to loopback, on a named volume, under the compose project `lagrange-loop`. Every loop command SHALL resolve its database through one function, taking the first that applies: `LAGRANGE_LOOP_DATABASE_URL`, the host profile's `database:`, an existing `ecto://localhost/lagrange_loop` that answers, else the loop's own Postgres. When it picks its own, `mix lagrange.loop setup` SHALL start it, wait until it accepts connections, then create and migrate the database.

#### Scenario: a workstation with no Postgres gets the loop's own {#coding-loop/FR-758/S1}
- **GIVEN** a workstation with Docker, no `LAGRANGE_LOOP_DATABASE_URL`, no host profile and no server at `localhost:5432`
- **WHEN** the person runs `mix lagrange.loop setup`
- **THEN** the `lagrange-loop` compose project runs, the loop's database is migrated in it, and `mix lagrange.loop status` reads that database

#### Scenario: a workstation's existing runs are kept {#coding-loop/FR-758/S2}
- **GIVEN** a workstation whose `ecto://localhost/lagrange_loop` holds runs
- **WHEN** the person runs `mix lagrange.loop setup`
- **THEN** no compose project starts, the loop keeps that database, and setup names it once
