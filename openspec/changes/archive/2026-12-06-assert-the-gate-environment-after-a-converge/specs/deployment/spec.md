## ADDED Requirements

### Requirement: `deployment/FR-485` - a host's locale is UTF-8 system-wide
The toolchain converge SHALL set `LANG=C.UTF-8` in `/etc/default/locale`,
so a login session, a user manager and every unit it starts run under a
UTF-8 locale without a row's `env` naming one.

#### Scenario: a fresh host's locale file {#deployment/FR-485/S1}
- **GIVEN** a host whose `/etc/default/locale` names no `LANG`, or `LANG=C`
- **WHEN** the toolchain converge runs twice
- **THEN** the file holds `LANG=C.UTF-8`, and the second converge changes nothing

### Requirement: `deployment/FR-486` - a loop host converge ends by checking the gate environment
After its other tasks, the `loop_host` converge SHALL check, as the loop
owner through `lagrange-as`, that:

- `mix archive` under the pinned toolchain lists `hex`, and `phx_new` when
  `lagrange_toolchain_phx_new_accounts` names any account;
- the pinned BEAM, started under the locale `/etc/default/locale` sets,
  reports `utf8` as its native filename encoding;
- `git config init.defaultBranch` is `main`;
- each repository row with a `probe` runs it with the row's
  `env` and exits 0.

A failed check SHALL fail the converge, naming the account, the check,
what it found and the fix. Every failed check is named, not only the first.

#### Scenario: a host that holds every invariant {#deployment/FR-486/S1}
- **GIVEN** a converged loop host with `phx_new` in the pinned `MIX_HOME`, `LANG=C.UTF-8`, git's default branch `main`, and a row whose `probe` exits 0
- **WHEN** the check runs
- **THEN** it passes and changes nothing

#### Scenario: an archive the pinned toolchain does not find {#deployment/FR-486/S2}
- **GIVEN** `phx_new` only in the owner's `~/.mix`, so `mix archive` under the toolchain lists hex alone
- **WHEN** the check runs
- **THEN** the converge fails naming the owner, `phx_new` and the pinned Elixir's `MIX_HOME`

#### Scenario: a latin1 locale {#deployment/FR-486/S3}
- **GIVEN** `/etc/default/locale` holding `LANG=C`
- **WHEN** the check runs
- **THEN** the converge fails naming `latin1` and `LANG=C.UTF-8` in `/etc/default/locale` as the fix

#### Scenario: git starts repositories on master {#deployment/FR-486/S4}
- **GIVEN** git's `init.defaultBranch` set to `master` for the owner
- **WHEN** the check runs
- **THEN** the converge fails naming `init.defaultBranch` and `/etc/gitconfig`

#### Scenario: a row's probe fails {#deployment/FR-486/S5}
- **GIVEN** a prepush row `resher` with `env: %{"RESHER_TEST_PG" => "container"}` and a `probe` that exits 1 with "Cannot connect to the Docker daemon"
- **WHEN** the check runs
- **THEN** the converge fails naming `resher`, the probe and that line, and with the same probe exiting 0 it passes, the probe having seen `RESHER_TEST_PG=container`
