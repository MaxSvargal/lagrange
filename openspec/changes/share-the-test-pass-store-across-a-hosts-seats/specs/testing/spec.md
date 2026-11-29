## ADDED Requirements

### Requirement: `testing/FR-1505` - a store path outside the git directory is used as given

When `tests: [store:]` in `.gatehouse.exs` starts with `/` or `~`, the pass
store SHALL be that path, expanded, and SHALL NOT be placed under the git
common directory. A store name that is neither SHALL stay under the git
common directory. The skip, failure, duration, steady and step records SHALL
sit beside the store as they do for a relative name. Two clones that resolve
the same store SHALL each skip a test whose key the other recorded as
passed. `mix gatehouse.durations --store` SHALL print the resolved store
directory.

#### Scenario: two clones share one store {#testing/FR-1505/S1}
- **GIVEN** two separate git clones of one repository, each with `.gatehouse.exs` setting `tests: [store: STORE]` for one absolute `STORE` in a temp dir, and test A passed in the first clone
- **WHEN** `mix gatehouse.affected --dry-run` runs in the second clone on the same tree
- **THEN** A is not selected and `STORE` holds A's key, and neither git directory holds a store

#### Scenario: a home-relative store expands per user {#testing/FR-1505/S2}
- **GIVEN** `tests: [store: "~/passes"]` and `HOME` set to a temp dir
- **WHEN** `mix gatehouse.durations --store` runs
- **THEN** it prints `<HOME>/passes`

#### Scenario: a relative name stays under the git directory {#testing/FR-1505/S3}
- **GIVEN** the default setting `gatehouse-test-passes`
- **WHEN** a test passes and its key is recorded
- **THEN** the key file is under `<git common dir>/gatehouse-test-passes`
