## MODIFIED Requirements

### Requirement: `engine/FR-419` — every executor call has a request key that changes when, and only when, the request does

Every call a stage makes to its executor SHALL have a request key, derived by
`Lagrange.Engine.Key` from these components and no others:

- the stage's input key;
- the call's name and its ordinal within the stage;
- the executor's identity and version;
- a digest of the canonical request the executor receives: the rendered
  prompt or tool arguments, the resolved profile values the executor reads,
  and the files the call is given.

The canonical request SHALL normalise every value that is particular to one
run rather than to the request: run, stage and project ids, workspace and
scratch paths, harness session ids and timestamps. Two calls that make the
same request in different runs SHALL have the same key. A change to any
component SHALL change the key.

The key SHALL be computed for every call in every mode. It names the call; it
does not decide whether the call is made. A replay SHALL take the executor's
version from the recordings imported for its run, when it has any, so a
recording replays on a host whose executor reports another version.

#### Scenario: the same request in two runs has one key {#engine/FR-419/S1}
- **WHEN** two runs of the same pipeline make a call with the same input key, call, executor, version and request, in different workspaces and sessions
- **THEN** both calls have the same request key

#### Scenario: each component changes the key {#engine/FR-419/S2}
- **WHEN** one component of a call's request key differs, the others equal
- **THEN** the key differs
- **AND** comparing the two keys' components names the one that differs

#### Scenario: run-scoped values are normalised out {#engine/FR-419/S3}
- **WHEN** a rendered request names its run's id, its workspace path and its session id
- **THEN** the canonical request holds none of the three
- **AND** replacing them with another run's values leaves the digest unchanged

#### Scenario: a replay keys under the recorded version {#engine/FR-419/S4}
- **WHEN** a run replays recordings imported for it under one executor version on a host whose executor reports another
- **THEN** the run's calls are keyed under the recorded version and served from the recordings
