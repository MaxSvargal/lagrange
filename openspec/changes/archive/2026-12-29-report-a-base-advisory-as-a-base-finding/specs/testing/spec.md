## ADDED Requirements

### Requirement: `testing/FR-1402` - an advisory the base already holds does not fail a lane

At the commit gate, at the hand-back and at a lane's prepush, `deps.audit`
SHALL report an advisory or retirement whose lock row the diff against the
base's merge base neither adds nor changes, and which the base's lock also
holds, as a base finding naming the package, the lock and the advisory,
and SHALL NOT fail on it. It SHALL record each base finding once per base
commit as an event `deps_base_finding`. A finding on a lock row the diff
adds or changes SHALL fail as before, and the run that lands on the base
SHALL fail on every finding.

#### Scenario: an advisory published after the lane began {#testing/FR-1402/S1}
- **GIVEN** a base whose `mix.lock` locks `idna` at a version an advisory names, and a lane whose diff changes no lockfile
- **WHEN** the lane's commit gate runs `deps.audit`
- **THEN** the step passes, prints one base finding naming `idna`, the lock and the advisory, and records one `deps_base_finding` event

#### Scenario: a lane that locks the vulnerable version fails {#testing/FR-1402/S2}
- **GIVEN** a base with no advisory, and a lane whose diff changes the `idna` row of `mix.lock` to a version an advisory names
- **WHEN** the lane's commit gate runs `deps.audit`
- **THEN** the step fails naming `idna` and the advisory
