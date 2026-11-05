## ADDED Requirements

### Requirement: `testing/FR-1049` - an edge a DSL forces is a standing row

A debt row in a compile-connected ratchet file MAY name, instead of an
end date, the DSL section that forces the edge, as
`# owner: <handle or change> forced: <section>`. The debt check SHALL
pass such a row with no end date while the row's source file has a
`<section> do ... end` block that names the module defined in the row's
target file. It SHALL fail the row, naming it and its owner, when the
block no longer names that module, and SHALL fail a `forced:` row with no
owner as it fails any debt row with no owner.

#### Scenario: a policies check that forces the edge {#testing/FR-1049/S1}
- **GIVEN** a row `lib/a/resource.ex	lib/a/checks/allows.ex  # owner: @o forced: policies` and a `resource.ex` whose `policies` block names `A.Checks.Allows`
- **WHEN** the debt check runs on any date
- **THEN** it passes the row

#### Scenario: the edge is no longer forced {#testing/FR-1049/S2}
- **GIVEN** the row of S1 and a `resource.ex` whose `policies` block no longer names `A.Checks.Allows`, while another line of the file still does
- **WHEN** the debt check runs
- **THEN** it fails, naming the row and `@o`, and saying the edge is no longer forced by `policies`

#### Scenario: a forced row without an owner {#testing/FR-1049/S3}
- **GIVEN** a row ending `# forced: policies`
- **WHEN** the debt check runs
- **THEN** it fails naming the row and the missing owner

### Requirement: `testing/FR-086` - a test run writes to an object-store bucket of its own

When the test kit is given `objects:`, a test run SHALL create a bucket
of its own, named for the run's OS process and a random suffix, with the
grants and CORS rule of the shared test bucket, before its first test.
Before it creates its bucket it SHALL empty and remove the buckets of
runs whose process is gone. When the object store's admin API cannot be
reached or refuses, the run SHALL use the shared bucket, say why once,
and SHALL NOT fail. This requirement adopts the id that
`lagrange_test_kit` already cites.

#### Scenario: a run's own bucket {#testing/FR-086/S1}
- **GIVEN** a reachable admin API and a test kit given `objects:`
- **WHEN** a run starts
- **THEN** the configured bucket is one named for the run's OS process, and it exists with the shared bucket's CORS rule

#### Scenario: a dead run's bucket is swept {#testing/FR-086/S2}
- **GIVEN** a bucket named for an OS process that is not alive, holding one object
- **WHEN** a run starts
- **THEN** that bucket no longer exists, and a bucket named for a live process is untouched

#### Scenario: no admin API {#testing/FR-086/S3}
- **GIVEN** an admin endpoint that refuses connections
- **WHEN** a run starts
- **THEN** the run uses the shared bucket, prints one line naming the reason, and its tests run

## MODIFIED Requirements

### Requirement: `testing/FR-298` — requirement ids cited in source are held by a spec

The OpenSpec check SHALL count, per namespace, the requirement ids cited in
tracked source that no living spec, active change or upstream spec holds,
and SHALL fail when a namespace's count exceeds its committed ceiling. The
next-id allocator SHALL never answer a number that tracked source cites.
Writing the rows (`mix gatehouse.openspec.cited --write`) SHALL lower a
row to its count and remove a row whose count is 0, and SHALL NOT raise a
row or add one: a namespace whose count is above its row, or that has no
row, SHALL be left as it is and named, with its count and its row.

#### Scenario: a new unheld citation fails {#testing/FR-298/S1}
- **WHEN** a source file cites a requirement id no spec holds, raising its namespace's count above the ceiling
- **THEN** the check fails naming the file and the id

#### Scenario: allocation skips a cited number {#testing/FR-298/S2}
- **WHEN** source cites `deployment/FR-075` and no spec holds it
- **THEN** the next deployment id is above every cited and held number

#### Scenario: writing never raises a row {#testing/FR-298/S3}
- **GIVEN** rows `agents 692` and `api 8`, and counts of 690 for `agents`, 9 for `api` and 1 for a namespace `ghost` with no row
- **WHEN** `mix gatehouse.openspec.cited --write` runs
- **THEN** the rows read `agents 690` and `api 8`, no `ghost` row is added, and the output names `api` with 9 over 8 and `ghost` with 1 and no row
