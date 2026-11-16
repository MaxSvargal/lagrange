## ADDED Requirements

### Requirement: `deployment/FR-305` - a mirror-only repository row makes no checkout

A `lagrange_loop_repos` row MAY carry `checkout`, a boolean defaulting to
true. With `checkout: false` the `loop_host` role SHALL still create the
row's mirror and honour `git_insteadof` urls naming it, and SHALL make no
clone, no `mix lagrange.loop setup` and no loop for it. The loop rows check
SHALL refuse, naming the row, a `checkout` that is not a boolean.

#### Scenario: a mirror-only row is mirrored and not cloned {#deployment/FR-305/S1}
- **GIVEN** rows `lagrange` and `ash_sdui` with `checkout: false`
- **WHEN** the role lists the rows it checks out
- **THEN** only `lagrange` is in the list the account tasks clone and set up, while the mirror and `git_insteadof` tasks still read every row

#### Scenario: a checkout that is not a boolean is refused {#deployment/FR-305/S2}
- **GIVEN** a row whose `checkout` is the string `no`
- **WHEN** the loop rows check runs
- **THEN** it refuses naming the row
