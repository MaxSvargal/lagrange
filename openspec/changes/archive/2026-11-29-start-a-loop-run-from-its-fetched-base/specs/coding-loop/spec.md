## ADDED Requirements

### Requirement: `coding-loop/FR-1504` - a loop run starts from its fetched base

`mix lagrange.loop run` SHALL fetch its base and fast-forward a local base
branch behind its upstream before it picks its start point, and SHALL run
on the dependencies of the commit it moved to.

#### Scenario: a stale local base moves before the start point {#coding-loop/FR-1504/S1}
- **GIVEN** a checkout whose local `main` is behind `origin/main` and a change that exists only on `origin/main`
- **WHEN** `mix lagrange.loop run CHANGE` starts
- **THEN** the local `main` is at `origin/main` and the run starts from it, not from `origin/green`

#### Scenario: a moved lock gets its dependencies first {#coding-loop/FR-1504/S2}
- **GIVEN** a checkout whose upstream base changes `mix.lock`
- **WHEN** `mix lagrange.loop run CHANGE` moves the base
- **THEN** it runs `mix deps.get` and the run continues on the new dependencies; a failed `deps.get` leaves the base where it was and the run refuses with the reason
