## ADDED Requirements

### Requirement: `gates/FR-015` - a package's test setup names no fixed address, login or service variable

`Gatehouse.SourceRules.AmbientServices` SHALL fail when a package's test
config, test helper or `test/support` file holds a loopback host with a
port, a database login inside a URL, or a read of a service variable
(`System.get_env`, `System.fetch_env!`) for a test server, endpoint or
credential, unless the file is inside `packages/lagrange_test_kit`. The
finding SHALL name the file, the line and the kit function to use. A diff
that adds this rule SHALL be judged on the whole tree (`verification/FR-1157`)
and SHALL fix every hit it finds in the same change. A test body that holds a
port number as data, and a line marked `# ambient-ok: REASON`, SHALL NOT be a
finding; the reason SHALL be non-empty.

#### Scenario: a hardcoded port in a package config fails {#gates/FR-015/S1}
- **GIVEN** a package test config that builds a repo URL from `localhost:5432` and an inline login
- **WHEN** the rule runs
- **THEN** it fails naming the file and line and pointing at the kit's database function

#### Scenario: the kit itself is exempt {#gates/FR-015/S2}
- **GIVEN** a file under `packages/lagrange_test_kit` that reads a host variable to ignore it
- **WHEN** the rule runs
- **THEN** it has no finding

#### Scenario: a port held as test data is not a finding {#gates/FR-015/S3}
- **GIVEN** a test body that asserts a parsed URL whose port is 5432
- **WHEN** the rule runs
- **THEN** it has no finding, and a setup line with `# ambient-ok:` and no reason is a finding

#### Scenario: the first run judges the whole tree {#gates/FR-015/S4}
- **GIVEN** a diff that adds the rule to a tree with one existing hit in an unchanged file
- **WHEN** `mix precommit` runs
- **THEN** it fails on that hit and names the unchanged file

### Requirement: `gates/FR-016` - a doctor names everything the machine lacks before any step starts

`mix gatehouse.doctor` SHALL check, for the machine and account that run the
gate, the executables and versions pinned in `mise.toml`, the Docker socket
for the current user (naming the `docker` group when it refuses and printing
the command a person runs, without running it), the ports the gate binds
(the heavy-run lock port, `GATEHOUSE_HEAVY_PORT`, among them), and free disk
(`keep-lanes-from-filling-the-disk`). It SHALL list every problem it finds in
one pass, each as "missing X, install with Y", and SHALL exit 75. The gate
SHALL run it as its first step on a machine that sets `GATEHOUSE_REFERENCE=1`
or `GATEHOUSE_LOOP=1`, so that the run ends `environment` (`testing/FR-1059`)
before a lane starts. It SHALL use the Docker probe of
`check-docker-before-the-docker-tier` and the `tools:` check of
`testing/FR-1106` when present, and SHALL add the version and group checks.

#### Scenario: every missing thing is listed in one pass {#gates/FR-016/S1}
- **GIVEN** a machine lacking `uv` and `sops`, with the Docker socket refused for the account
- **WHEN** `mix gatehouse.doctor` runs
- **THEN** it prints three lines, each "missing X, install with Y" (the Docker line names the group), and exits 75

#### Scenario: a wrong version is a problem {#gates/FR-016/S2}
- **GIVEN** `mise.toml` pins a tool at one version and the machine has another on `PATH`
- **WHEN** the doctor runs
- **THEN** it lists the tool with both versions

#### Scenario: a bound gate port is a problem {#gates/FR-016/S3}
- **GIVEN** another process holding the heavy-run lock port
- **WHEN** the doctor runs
- **THEN** it names the port and, when the system says, the process that holds it

#### Scenario: a healthy machine passes quietly {#gates/FR-016/S4}
- **GIVEN** a machine with every pin, Docker, free ports and disk
- **WHEN** the doctor runs
- **THEN** it exits 0 and prints one line

### Requirement: `gates/FR-017` - the reference machine's verdict is the record for the trunk

A machine with `GATEHOUSE_REFERENCE=1` SHALL run the full run of `gates/FR-010`
from a fresh clone of the head in an empty directory, after the doctor of
`gates/FR-016`, with a test server of its own (`testing/FR-1107`), with no
recorded pass consulted and no database or build left by an earlier run, and
SHALL stamp the note `reference`. A full run on a machine without the marker
SHALL stamp its note `advisory`, and a `prepush` pass there SHALL be recorded
`advisory`; the push SHALL be allowed. The landing block of `gates/FR-011`
SHALL ignore an `advisory` note: it SHALL NOT set the block and SHALL NOT clear
it. A note with no stamp, written before this requirement, SHALL count as
`reference`.

#### Scenario: the run starts from a fresh clone {#gates/FR-017/S1}
- **GIVEN** a reference machine with an old checkout holding built output and migrated databases
- **WHEN** the reference run starts
- **THEN** it runs from a new clone in an empty directory, creates its databases empty, and the note is stamped `reference`

#### Scenario: a Mac pass is advisory {#gates/FR-017/S2}
- **GIVEN** a machine without the marker
- **WHEN** `prepush` passes, and then `mix lagrange.full_run` runs there
- **THEN** the prepush record says `advisory`, the push is allowed, and the full run's note is stamped `advisory`

#### Scenario: an advisory note never clears the block {#gates/FR-017/S3}
- **GIVEN** a `red` reference note on the trunk and a later `green` note stamped `advisory`
- **WHEN** the lander reads the notes
- **THEN** the block stays set

#### Scenario: a failed doctor leaves no note {#gates/FR-017/S4}
- **GIVEN** a reference machine whose doctor lists a problem
- **WHEN** the reference run starts
- **THEN** the run ends `environment`, no note is written for the head, and the problem is named

### Requirement: `gates/FR-018` - a nightly reference run covers everything once a day

Once per UTC day, the runner on a reference machine SHALL start a reference
run (`gates/FR-017`) at the newest head of `main` that has no `reference`
note from that day, running every step, every package and the repeat check of
`testing/FR-079` for each package, with keep-going on. The note SHALL carry
the date. A day with no new head SHALL start no run. A run that is still going
when the next day begins SHALL finish and SHALL NOT be started twice.

#### Scenario: one run per day at the newest head {#gates/FR-018/S1}
- **GIVEN** three heads landed since the last nightly run
- **WHEN** the UTC day changes
- **THEN** one reference run starts at the newest head and runs every package

#### Scenario: a quiet day starts nothing {#gates/FR-018/S2}
- **GIVEN** no head since the last nightly note
- **WHEN** the UTC day changes
- **THEN** no run starts

#### Scenario: a long run is not doubled {#gates/FR-018/S3}
- **GIVEN** a nightly run still going at midnight UTC
- **WHEN** the next day begins
- **THEN** no second run starts until it ends
