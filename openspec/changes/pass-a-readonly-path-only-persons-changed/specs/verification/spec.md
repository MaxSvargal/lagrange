## ADDED Requirements

### Requirement: `verification/FR-9121` - the readonly step passes a path only persons changed

The `readonly` step SHALL pass, for every actor, a path matching a `readonly:` glob when every commit between where HEAD left the base and HEAD that changes it is a person commit and the working tree leaves it as committed. A person commit SHALL be the one `verification/FR-1277` recognizes: it carries `Approved-By: person` and a `Person:` trailer whose email is the commit's author email and is listed in `persons:` of `.gatehouse.exs` as the base holds it. A path any other commit changes, or the working tree changes, SHALL stay a finding.

#### Scenario: a person's archive passes an agent's run {#verification/FR-9121/S1}
- **GIVEN** `readonly: ["openspec/specs/**"]`, `persons: ["p@example.com"]` and one commit authored by `p@example.com` with `Approved-By: person` and `Person: P <p@example.com>` that modifies, deletes and adds files under `openspec/specs/`
- **WHEN** the step runs with the agent actor
- **THEN** it passes

#### Scenario: an agent commit in the range blocks its path {#verification/FR-9121/S2}
- **GIVEN** the person commit of S1 changing `a` and `b`, then an agent commit changing `a`
- **WHEN** the step runs with the agent actor
- **THEN** it blocks naming `a` and not `b`

#### Scenario: a person-looking author is not enough {#verification/FR-9121/S3}
- **GIVEN** a commit authored by `p@example.com` without the trailers, or an agent's commit carrying copied trailers, or a commit whose author and `Person:` the range itself added to `persons:`
- **WHEN** the step runs with the agent actor
- **THEN** it blocks naming the path
