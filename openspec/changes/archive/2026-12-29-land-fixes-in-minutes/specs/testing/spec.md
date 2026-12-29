## ADDED Requirements

### Requirement: `testing/FR-9182` - a trunk push never runs a whole precommit

`mix gatehouse.passed precommit COMMIT` SHALL pass, short of a pass recorded
on COMMIT's tree or a `prepush` pass, on the newest of COMMIT's last 50
ancestors with a recorded precommit pass when every path changed between it and
COMMIT is under `openspec/` or `docs/` or ends in `.md`, outside any
`priv/gettext/`. Otherwise, when the checkout is clean at COMMIT, it SHALL run
`mix gatehouse.run precommit --since ANCESTOR` and pass when that is green;
with the checkout elsewhere it SHALL refuse naming that command. With no passed
ancestor it SHALL refuse as before. It SHALL never run the whole gate.
`mix gatehouse.run precommit --since REF` SHALL scope the precommit's steps by
the paths changed since REF, as it scopes every other gate
(`verification/FR-1180`).

#### Scenario: a passed tree under another commit {#testing/FR-9182/S1}
- **GIVEN** a recorded precommit pass on a tree
- **WHEN** a commit with that same tree is pushed
- **THEN** the push passes and no step runs

#### Scenario: only paths no compile or test reads changed {#testing/FR-9182/S2}
- **GIVEN** a passed ancestor, and since it only an OpenSpec `contract.yaml`, a file under `docs/` and a `README.md` changed
- **WHEN** the head is pushed
- **THEN** the push passes naming the ancestor whose pass stands, and no step runs

#### Scenario: code changed since a passed ancestor {#testing/FR-9182/S3}
- **GIVEN** a passed ancestor, and since it a code file or a file under `priv/gettext/` changed
- **WHEN** the head is pushed from a checkout clean at it
- **THEN** only `mix gatehouse.run precommit --since ANCESTOR` runs and its exit decides
- **AND** from a checkout elsewhere the push is refused naming that command, and with no passed ancestor it is refused, both running no step

#### Scenario: precommit since a ref {#testing/FR-9182/S4}
- **GIVEN** a step scoped to `lib/**` and a step with no scope
- **WHEN** `precommit` runs since a ref after which only `notes.md` changed, then since one before a change to `lib/a.ex`
- **THEN** only the unscoped step runs first, and both run second
