## ADDED Requirements

### Requirement: `deployment/FR-1529` - a forward to a check host carries main

When a fleet (`deployment/FR-478`) fills a repository row's `forward` with a host whose role is `:check`, the mirror's
forward to it SHALL push every head and tag, `refs/heads/main` included, whatever the mirror's `green` names; a check
host judges commits that are not proven yet. A forward the fleet fills with a `:loop` host, and a row's own `forward`
URL, SHALL keep the hold of `deployment/FR-443`.

#### Scenario: a fleet forward to a check host is not held {#deployment/FR-1529/S1}
- **GIVEN** a fleet with `dev` (loop) then `check` (check), both holding `lagrange`
- **WHEN** `dev`'s rows are derived and its mirror hook rendered
- **THEN** the `lagrange` row has `forward_hold: false` and the hook forwards to `check`'s mirror with hold 0

#### Scenario: a fleet forward to a loop host is held {#deployment/FR-1529/S2}
- **GIVEN** a fleet whose next host after the deriving host for `lagrange` is a loop host
- **WHEN** the rows are derived and the hook rendered
- **THEN** the `lagrange` row has `forward_hold: true` and the hook forwards with hold 1

#### Scenario: a row's own forward URL is held {#deployment/FR-1529/S3}
- **GIVEN** the fleet of S1 and a `lagrange` row that sets its own `forward`
- **WHEN** the rows are derived and the hook rendered
- **THEN** the row is unchanged, without `forward_hold`, and the hook forwards to its URL with hold 1
