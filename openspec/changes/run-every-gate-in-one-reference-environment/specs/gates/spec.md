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

### Requirement: `gates/FR-018` - the daily run of every package is the keyless full run of the trunk

The run that covers every package of `main` with no recorded pass SHALL be
the keyless full run of `gates/FR-010`, which
`block-the-next-landing-on-a-red-full-run` owns and starts after each push
of `main`. A machine that sets `GATEHOUSE_REFERENCE=1` SHALL start no
second, nightly run of its own, and a day with no new head of `main` SHALL
start no run.

#### Scenario: a quiet day starts nothing {#gates/FR-018/S2}
- **GIVEN** a machine with `GATEHOUSE_REFERENCE=1` and no head of `main` since the last full-run note
- **WHEN** the UTC day changes
- **THEN** no run starts
