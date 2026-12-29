## ADDED Requirements

### Requirement: `deployment/FR-474` - a converge names and records its Lagrange revision
`mix host.converge` SHALL read the commit of the Lagrange checkout that
holds the `lagrange_host` it runs, and the commit of the `lagrange` entry
of the repository's `mix.lock`. It SHALL print one `lagrange` row: `ok`
when the two are equal, `warn` naming both when they differ, and `warn`
naming the README's `lagrange_source/1` pin when the lock has no entry. It
SHALL NOT stop on either warning. With a known commit it SHALL pass the
commit and its ref to the play as `lagrange_source`, and the `loop_host`
role SHALL write them, with the converge's tags, to
`lagrange_loop_source_file` (`/etc/lagrange/lagrange-source`) under any
tag selection.

#### Scenario: a repository with no pin warns and converges {#deployment/FR-474/S1}
- **GIVEN** a loop host repository whose `mix.lock` has no `lagrange` entry
- **WHEN** `mix host.converge --dry-run` plans the play
- **THEN** a `warn lagrange` row names the checkout's commit and the `lagrange_source` pin, the play's arguments hold `lagrange_source` with that commit, and the converge exits 0

#### Scenario: a checkout at the pin {#deployment/FR-474/S2}
- **GIVEN** a repository whose `mix.lock` pins the checkout's own commit
- **WHEN** `mix host.converge --dry-run` plans the play
- **THEN** the row is `ok lagrange` with that commit

#### Scenario: the record survives a tag-scoped converge {#deployment/FR-474/S3}
- **GIVEN** `lagrange_source` with commit C and ref `fix`
- **WHEN** the `loop_host` role's source task runs under `--tags access`
- **THEN** `lagrange_loop_source_file` holds `commit C`, `ref fix` and `tags access`

### Requirement: `deployment/FR-475` - a converge of one host from a chosen Lagrange ref
`mix host.converge --host NAME --lagrange REF` SHALL resolve `REF` to a
commit in the Lagrange checkout, fetching it from `origin` when absent,
SHALL make or reuse a clone at that commit under
`_build/lagrange/<commit>` of the repository, and SHALL run
`mix host.converge` with the other arguments in the repository with
`LAGRANGE_PATH` naming the clone and `LAGRANGE_SOURCE_REF` naming `REF`,
exiting with its status. Without `--host` it SHALL refuse before any git
or play command.

#### Scenario: a branch the checkout holds {#deployment/FR-475/S1}
- **GIVEN** a Lagrange checkout with branch `fix` at commit B ahead of its `HEAD`
- **WHEN** `mix host.converge --host dev --lagrange fix --check` runs
- **THEN** the converge runs again as `mix host.converge --host dev --check` with `LAGRANGE_PATH` naming a clone whose `HEAD` is B and `LAGRANGE_SOURCE_REF` `fix`

#### Scenario: no host named {#deployment/FR-475/S2}
- **WHEN** `mix host.converge --lagrange fix` runs
- **THEN** it fails naming `--host`, and no command runs

### Requirement: `deployment/FR-476` - the loop probe names where a host's files come from
`mix host.probe --loop` SHALL read the host's `lagrange_loop_source_file`
as the loop owner and print one `lagrange` row: `ok` when its commit is the
one this repository converges from (`deployment/FR-474`), `warn` naming
the host's commit, ref and tags, this repository's commit and ref, and
`mix host.converge --check` when they differ, and `warn` when the host has
no record.

#### Scenario: a host converged from a branch {#deployment/FR-476/S1}
- **GIVEN** a host whose record names commit B, ref `fix` and tags `all`, and a repository converging from commit A
- **WHEN** `mix host.probe --loop` runs
- **THEN** a `warn` row names B, `fix`, A and `mix host.converge --check`

#### Scenario: a host converged from this repository's revision {#deployment/FR-476/S2}
- **GIVEN** a host whose record names the commit this repository converges from
- **WHEN** `mix host.probe --loop` runs
- **THEN** the `lagrange` row is `ok`
