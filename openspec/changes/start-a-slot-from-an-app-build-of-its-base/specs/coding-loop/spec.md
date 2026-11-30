## ADDED Requirements

### Requirement: `coding-loop/FR-1638` - a slot starts from a private copy of the own-app build of its base

After the seed of a lock key is whole, the loop host SHALL compile the root and each package of the scratch checkout at
the base sha and keep the own apps of each `_build/<env>/lib` (every app not named in `deps/`) under
`<warm>/<key>/apps/<sha>/`, sealed by a `COMPLETE` file written last by rename that names the sha and the size of every
file. Seeding a slot SHALL copy, never link, the entry of the newest sha that is an ancestor of the slot's base and
whole, for each package whose key the entry names, keeping the files' times, and SHALL repoint every link that names
the scratch checkout at the slot. A package missing from the entry, failing its build, or at another key SHALL build
as before.

#### Scenario: a slot at the base compiles nothing {#coding-loop/FR-1638/S1}
- **GIVEN** a fixture repository with a root project and one package that has one own app, a built store for sha S, and a slot whose base is S
- **WHEN** the slot is seeded and `mix compile` runs in the root and in the package
- **THEN** each compile reports no file compiled, the store's files are unchanged, and the slot's `_build` holds a copy (not a link) of each own app

#### Scenario: a slot behind the base compiles only the diff {#coding-loop/FR-1638/S2}
- **GIVEN** the store of S and a base B one commit later that changes one source of the package
- **WHEN** the slot at B is seeded and `mix compile` runs
- **THEN** the store of S is chosen, and the compile reports exactly the changed file and the modules that depend on it at compile time

### Requirement: `coding-loop/FR-1639` - a copied build is valid at the slot's path

A copy of an own-app build SHALL leave Mix with nothing to recompile when the slot's sources equal the store's: the
manifest's working directory SHALL name the slot's package path (rewritten at the copy, or the slot's compile SHALL skip
the check), the manifest's modification time SHALL be kept, and an app whose manifest is not the version the loop host's
Elixir writes SHALL NOT be copied. A store built by another Elixir version, OTP release or lock key SHALL be dropped,
and the slot SHALL prepare as before.

#### Scenario: the slot is at another path than the scratch {#coding-loop/FR-1639/S1}
- **GIVEN** a store built at path P1 and a slot whose package is at path P2
- **WHEN** the slot is seeded and `mix compile` runs with the sources unchanged
- **THEN** no file is compiled, and Mix's output does not contain a full rebuild caused by a changed working directory

#### Scenario: a store Mix would find stale is a miss {#coding-loop/FR-1639/S2}
- **GIVEN** a store whose manifest carries another version number, and another store whose key names another OTP release
- **WHEN** a slot is seeded
- **THEN** neither is copied, the prepared event reads `apps: stale`, and the slot prepares as without a store

### Requirement: `coding-loop/FR-1640` - the figure, the record and the collection

The `prepared` event SHALL record `apps: hit | stale | miss`. The store of a key SHALL keep its 2 newest shas and remove
older ones after the next build, and SHALL go with the key when the key is pruned. The median Lagrange slot
preparation over one day of slots seeded with `apps: hit` SHALL be under 300 s.

#### Scenario: the event names the store {#coding-loop/FR-1640/S1}
- **GIVEN** a fixture slot seeded from a whole store, and another from none
- **WHEN** each is prepared
- **THEN** the first event carries `apps: hit` and the second `apps: miss`

#### Scenario: only 2 shas stay {#coding-loop/FR-1640/S2}
- **GIVEN** stores for shas S1, S2 and S3 of one key, built in that order
- **WHEN** the third build ends
- **THEN** the key holds S2 and S3 only, and a key pruned with `prune/3` loses its stores too
