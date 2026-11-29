## ADDED Requirements

### Requirement: `testing/FR-1599` - the starter's syntax check installs Galaxy collections from a cache

`LagrangeHost.Tools` SHALL keep installed collections in one cache directory
per user, keyed by the SHA-256 of the `requirements.yml` it installs, and SHALL
point the playbook's `.collections` directory at that cache entry. When the
entry for the hash is complete, an install SHALL run no `ansible-galaxy`
command and make no request to galaxy.ansible.com, also in a freshly generated
tree such as the starter product's `tmp/starter`.

#### Scenario: a fresh starter tree reuses the cache {#testing/FR-1599/S1}
- **GIVEN** a cache entry for the hash of a `requirements.yml` and a new generated tree with that file and no `.collections`
- **WHEN** `LagrangeHost.Tools.ensure_dir/4` runs with an install stub
- **THEN** the stub is not called, it returns `:current`, and the tree's `.collections` resolves to the cache entry

#### Scenario: a changed requirements file installs once {#testing/FR-1599/S2}
- **GIVEN** the cache of S1 and a `requirements.yml` with one more collection
- **WHEN** `ensure_dir/4` runs twice in two fresh trees
- **THEN** the install stub is called once and both trees resolve to the new entry

### Requirement: `testing/FR-1600` - a step that passes on its overload rerun unskips the steps it blocked

When a step's overload rerun (`testing/FR-1349`) passes, every step the gate
marked blocked only by that step SHALL run in the same gate run, as it would
have run had the step passed first, before the gate's summary. A step blocked
by another failed step SHALL stay blocked.

#### Scenario: the blocked suite runs after the green rerun {#testing/FR-1600/S1}
- **GIVEN** a gate whose step A fails at a load over the ceiling, step B needs A, and A's rerun passes
- **WHEN** the gate ends
- **THEN** B ran and is reported with its own status, A is reported `ENVIRONMENT (overload)`, and the gate passes when B passes

#### Scenario: a step blocked by a real red stays blocked {#testing/FR-1600/S2}
- **GIVEN** the gate of S1 where B also needs step C, which failed under the ceiling
- **WHEN** the gate ends
- **THEN** B is reported skipped behind C and the gate is red on C

### Requirement: `testing/FR-1601` - a gate with no failed step is classed environment

A gate whose results hold no failed step, but one or more steps skipped
behind an environment result or a passed rerun, SHALL NOT end as a red. It
SHALL name each skipped step and its blocker as environment, write no culprit,
and exit 75.

#### Scenario: zero failed and two skipped exits 75 {#testing/FR-1601/S1}
- **GIVEN** gate results of one `ENVIRONMENT (overload)` step and two steps skipped behind it
- **WHEN** the summary is written
- **THEN** it raises no Mix error, prints an `environment:` line naming both skipped steps, and the gate exits 75
