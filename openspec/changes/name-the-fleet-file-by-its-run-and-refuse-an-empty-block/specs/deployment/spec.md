## ADDED Requirements

### Requirement: `deployment/FR-1518` - the fleet vars file is named by its run and removed after it

`mix host.converge` SHALL write the fleet's values for the host to a file in `System.tmp_dir!()` whose name holds the OS process id and at least 16 characters drawn from `:crypto.strong_rand_bytes/1`, and no counter that is unique only inside one VM. It SHALL create the file exclusively with mode `0600`, and SHALL stop the converge, naming the path, when the path exists. It SHALL delete the file when the play ends, whether the play passes, exits non-zero or raises.

#### Scenario: two converges write two files {#deployment/FR-1518/S1}
- **GIVEN** a host repository naming a fleet
- **WHEN** `mix host.converge` plans the play twice in one second
- **THEN** the two `-e @FILE` paths differ, each name holds `System.pid()` and at least 16 random characters, and neither matches `lagrange-fleet-<digits>.json`

#### Scenario: a path that exists is never overwritten {#deployment/FR-1518/S2}
- **GIVEN** a file already at the path the converge drew
- **WHEN** `mix host.converge` creates its file
- **THEN** it stops before Ansible with a message naming the path, and the existing file is unchanged

#### Scenario: the file is gone after the play {#deployment/FR-1518/S3}
- **GIVEN** a runner that exits 0 and one that exits 2
- **WHEN** `mix host.converge` ends
- **THEN** no file named by `-e @FILE` exists, in both cases

### Requirement: `deployment/FR-1519` - a converge never writes an empty authorized block for a host that has clients

`LagrangeHost.Fleet.vars/3` SHALL return an error, and `mix host.converge` SHALL stop before Ansible, when the derived `authorized` list of the host is empty and the fleet gives the host clients (a host that forwards to it, or routes to it as a seat). The message SHALL name the fleet file, the host and each client, and say to record the client's key with `mix host.fleet add`. A host with no clients SHALL keep an empty list.

#### Scenario: clients with no recorded key stop the converge {#deployment/FR-1519/S1}
- **GIVEN** a fleet in which `dev` forwards `lagrange` to `check`, and `dev`'s row has no `fleet_key`
- **WHEN** `mix host.converge --host check` runs
- **THEN** it stops before Ansible with a message naming `fleet.exs`, `check` and `dev`, and no vars file is written

#### Scenario: a host without clients converges with an empty list {#deployment/FR-1519/S2}
- **GIVEN** the fleet of S1 and the host `dev`, which nothing forwards to
- **WHEN** `mix host.converge --host dev` plans the play
- **THEN** the vars file holds `authorized: []` and the converge goes on
