## MODIFIED Requirements

### Requirement: `verification/FR-056` — the agent docs report their rule count and byte size

`docs.rules` SHALL report, without failing, any doc `.gatehouse.exs` names
under `docs:` (for Lagrange, `CLAUDE.md` and `docs/agents/*.md`) that is
over its row in `docs/agents/bytes.ceiling` or that no row measures,
naming the file or pool, its size and its row. A row SHALL name a file or
a glob pool (`verification/FR-1091`), and a doc `.gatehouse.exs` declares
cold SHALL have no row. `docs.rules` SHALL keep no count of rule blocks.
`mix docs.rules --write` SHALL lower a row only as its band allows
(`verification/FR-1090`).

#### Scenario: a dropped rule is reported {#verification/FR-056/S1}
- **WHEN** a rule paragraph is deleted from `docs/agents/testing.md`
- **THEN** `docs.rules` reads no `rules.count` file and prints no number of rules

#### Scenario: a file over its ceiling is reported {#verification/FR-056/S2}
- **WHEN** `docs/agents/conventions.md` grows past its row in `bytes.ceiling` in a diff that touches it
- **THEN** `docs.rules` passes and prints the file, its size and its row

#### Scenario: a new file is reported {#verification/FR-056/S3}
- **WHEN** `docs/agents/new-topic.md` is added with no row in `bytes.ceiling`
- **THEN** `docs.rules` passes and prints the file

#### Scenario: write only lowers {#verification/FR-056/S4}
- **GIVEN** a bytes band of 10% or 512 and three docs with rows of 11000, measured at 9000, 10000 and 12000
- **WHEN** `mix docs.rules --write` runs
- **THEN** the first row falls to 9900, and the second and third rows are unchanged

#### Scenario: a cold doc has no row {#verification/FR-056/S5}
- **GIVEN** `docs/measurements/2026.md` declared cold
- **WHEN** it grows by 20000 bytes and `docs.rules` runs
- **THEN** nothing is printed about it, and `--write` adds no row for it

### Requirement: `verification/FR-071` — every capability spec's size is reported against its byte ceiling

The spec check SHALL report a finding when an
`openspec/specs/<cap>/spec.md` is larger than the one spec cap the gate
configuration declares, naming the file, its size and the cap, and SHALL
NOT fail for it (`testing/FR-059`). The check SHALL read no
per-capability row, so a new capability SHALL need none.

#### Scenario: a spec over its ceiling fails {#verification/FR-071/S1}
- **GIVEN** a spec cap of 160000
- **WHEN** `openspec/specs/billing/spec.md` grows to 160200 bytes
- **THEN** the check reports a finding naming the file, 160200 and 160000, and passes

#### Scenario: a new capability needs a row {#verification/FR-071/S2}
- **WHEN** a capability spec of 4000 bytes is added and the cap is 160000
- **THEN** the check passes with no finding and no row is asked for

#### Scenario: write only lowers {#verification/FR-071/S3}
- **GIVEN** a checkout that still holds `openspec/specs/bytes.ceiling` with a row of 9000 for a spec of 12000 bytes
- **WHEN** the check runs with `--write` and a cap of 160000
- **THEN** it writes no row, reports no finding for that spec, and names the row file as no longer read

## ADDED Requirements

### Requirement: `verification/FR-1090` - a limit row carries a band and falls only past two bands

Each limit kind SHALL declare a band as a percentage and a floor, and a
measure's band SHALL be the larger of that percentage of the measure,
rounded up, and the floor; a kind declared with a headroom count SHALL
have that count as its floor and no percentage. A write SHALL lower a
limit row only when the row exceeds the measure by more than twice the
measure's band, and SHALL then set it to the measure plus one band. This
SHALL hold for every write that lowers a limit row, including a green
run's.

#### Scenario: small growth passes {#verification/FR-1090/S1}
- **GIVEN** a bytes kind with a band of 10% or 512, and a doc whose row of 8800 was written at a measure of 8000
- **WHEN** the doc grows to 8700 bytes
- **THEN** the step reports nothing about it

#### Scenario: a small shrink leaves the row {#verification/FR-1090/S2}
- **GIVEN** the same kind and a row of 8800
- **WHEN** the doc shrinks to 7900 bytes and a write runs
- **THEN** the row stays 8800

#### Scenario: a large shrink lowers to measure plus band {#verification/FR-1090/S3}
- **GIVEN** the same kind and a row of 8800
- **WHEN** the doc shrinks to 6000 bytes and a write runs
- **THEN** the row reads 6600

#### Scenario: a headroom count is a floor {#verification/FR-1090/S4}
- **GIVEN** a kind declared with `headroom: 80` and a row of 1000
- **WHEN** a write runs with a measure of 800, and again with a measure of 950
- **THEN** the row reads 880 after the first, and stays 1000 after the second

### Requirement: `verification/FR-1091` - a glob row is one limit for every file it matches

A limit row whose key is a glob SHALL measure the sum of every file it
matches and SHALL be checked, banded and lowered as one row. A file a glob
row matches SHALL need no row of its own, and a file two rows match SHALL
fail the step naming both rows.

#### Scenario: text moves inside a pool {#verification/FR-1091/S1}
- **GIVEN** a row `docs/agents/testing*.md 58627` and seven matching docs summing 54994 bytes
- **WHEN** a diff moves 900 bytes from `testing-fixtures.md` to `testing-runs.md` and adds 600 more to `testing-runs.md`
- **THEN** `docs.rules` reports nothing about either file

#### Scenario: a file in two rows {#verification/FR-1091/S2}
- **GIVEN** the pool row above and a row for `docs/agents/testing-runs.md`
- **WHEN** `docs.rules` runs
- **THEN** it fails naming both rows

### Requirement: `verification/FR-1092` - a step answers only for the limits its diff touched

A gate step SHALL count a limit finding toward its outcome only when the
run's diff against its base touches a file the row measures, and SHALL
print no other limit finding; a run with no base SHALL count every
finding. For a violation count, a touched file with a hit it did not have
on the base SHALL be warned naming the file and the rule. `mix
gatehouse.limits` SHALL list every row over its limit with its size, row
and owner, and SHALL order the docs by size times the number of sessions
that read them as `mix gatehouse.docs_reads` reports, saying so when no
reads are available.

#### Scenario: an untouched overrun is not the lane's {#verification/FR-1092/S1}
- **GIVEN** `docs/agents/gates.md` over its row on the base, and a diff that touches only `packages/lagrange_engine/lib`
- **WHEN** `precommit` runs
- **THEN** the `docs.rules` step ends `ok` and prints nothing about `gates.md`

#### Scenario: a touched overrun is the lane's {#verification/FR-1092/S2}
- **GIVEN** the same base, and a diff that edits `docs/agents/gates.md`
- **WHEN** `precommit` runs
- **THEN** the step ends `warned`, naming `gates.md`, its size and its row

#### Scenario: a pool member touches the pool {#verification/FR-1092/S3}
- **GIVEN** a pool row `docs/agents/testing*.md` over its limit, and a diff that edits `docs/agents/testing-tiers.md`
- **WHEN** `precommit` runs
- **THEN** the step ends `warned`, naming the pool, its sum and its row

#### Scenario: a new violation in a touched file {#verification/FR-1092/S4}
- **GIVEN** a package whose `modules_over_400` count is already above its row, and a diff that grows one of its modules from 390 to 410 lines
- **WHEN** the complexity step runs
- **THEN** the step ends `warned` naming that module, and the modules already over 400 that the diff did not touch are not printed

#### Scenario: the owner report lists every overrun {#verification/FR-1092/S5}
- **GIVEN** two docs over their rows, one read in 30 sessions and one in 2
- **WHEN** `mix gatehouse.limits` runs
- **THEN** both are listed with size, row and owner, the first above the second

#### Scenario: no reads available {#verification/FR-1092/S6}
- **GIVEN** a checkout with no session transcripts
- **WHEN** `mix gatehouse.limits` runs
- **THEN** it orders the docs by size and says that no reads were found

### Requirement: `verification/FR-1093` - a raised limit row names the change that decided it

A limit row whose value is higher than on the diff's base SHALL end in
`# change: <id>`, and the gate SHALL fail a raised row without it, naming
the row and the tail to add. `mix openspec.check` SHALL fail when that
change is neither open nor archived, or when its design does not name the
row's file or glob. A new row SHALL need no tail.

#### Scenario: a raise without a tail {#verification/FR-1093/S1}
- **GIVEN** a base row `docs/agents/conventions.md 17087`
- **WHEN** a diff sets it to 19000 with no tail and the gate runs
- **THEN** the step fails naming the row and `# change: <id>`

#### Scenario: a raise a change decided {#verification/FR-1093/S2}
- **GIVEN** the same base row, and an open change whose design names `docs/agents/conventions.md`
- **WHEN** a diff sets the row to `19000 # change: <that change>` and the gate and `mix openspec.check` run
- **THEN** both pass

#### Scenario: a change that never decided it {#verification/FR-1093/S3}
- **GIVEN** a raised row whose tail names a change whose design does not name the file
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the change and the file

#### Scenario: a new row {#verification/FR-1093/S4}
- **WHEN** a diff adds a row for a new doc with no tail
- **THEN** the gate passes

### Requirement: `verification/FR-1094` - a hot doc over its row fails the diff that touched it

A doc `.gatehouse.exs` declares hot SHALL fail the `docs.rules` step when
the diff touches it and its size, or its pool's sum, is over its row,
naming the file, its size and its row. A hot doc over its row that the
diff does not touch SHALL appear only in `mix gatehouse.limits`.

#### Scenario: growing the always-loaded doc {#verification/FR-1094/S1}
- **GIVEN** `CLAUDE.md` declared hot with a row of 4750 and a size of 4238
- **WHEN** a diff adds 600 bytes to it and `precommit` runs
- **THEN** the step fails naming `CLAUDE.md`, 4838 and 4750

#### Scenario: a lane that did not touch it {#verification/FR-1094/S2}
- **GIVEN** `CLAUDE.md` over its row on the base
- **WHEN** a diff touching only `packages/gatehouse/lib` runs `precommit`
- **THEN** the `docs.rules` step ends `ok`
