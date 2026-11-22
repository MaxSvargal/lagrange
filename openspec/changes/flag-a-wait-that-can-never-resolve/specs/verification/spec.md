## ADDED Requirements

### Requirement: `verification/FR-1362` - a dependency that can never land blocks the approval

The graph check SHALL report a blocking finding of kind `unresolvable` for
each `depends_on` edge of the change whose wait could never end: the
dependency is withdrawn; it has no open task and is not archived; following
`depends_on` from it leads back to the change; or the change cites a
requirement that is neither in the living specs nor added or modified by
the dependency's delta. The finding SHALL name the edge and its reason.

#### Scenario: a dependency that was withdrawn {#verification/FR-1362/S1}
- **GIVEN** draft `a` with `depends_on: [b]` and change `b` with status `withdrawn`
- **WHEN** the graph check runs on `a`
- **THEN** it reports one blocking `unresolvable` finding naming `a -> b` and the reason `withdrawn`

#### Scenario: a cycle through an approved change {#verification/FR-1362/S2}
- **GIVEN** draft `a` with `depends_on: [b]`, and approved change `b` with `depends_on: [a]`
- **WHEN** the graph check runs on `a`
- **THEN** it reports one blocking `unresolvable` finding naming the cycle `a -> b -> a`
