## ADDED Requirements

### Requirement: `deployment/FR-453` - a loop host converge hardens sshd
When the inventory's `ansible_user` of a `kind: :loop_host` host is set and
is not `root`, `mix host.converge` SHALL pass `lagrange_admin_verified=true`
to the play, so the `access` role hardens sshd. With `root`, or with none,
it SHALL NOT pass it.

#### Scenario: a converge as a non-root owner hardens {#deployment/FR-453/S1}
- **GIVEN** a loop host inventory whose `ansible_user` is `admin`
- **WHEN** `mix host.converge --dry-run` plans the play
- **THEN** its arguments hold `-e lagrange_admin_verified=true`

#### Scenario: a converge as root does not {#deployment/FR-453/S2}
- **GIVEN** a loop host inventory whose `ansible_user` is `root`
- **WHEN** `mix host.converge --dry-run` plans the play
- **THEN** its arguments hold no `lagrange_admin_verified`

### Requirement: `deployment/FR-454` - a check host authorizes its gate clients
The `loop_host` role SHALL write each `lagrange_loop_gate_clients` row's
`key` into the owner's `~/.ssh/authorized_keys` inside one managed block,
each line prefixed `restrict`, and SHALL keep the lines outside the block.

#### Scenario: two clients, one later dropped {#deployment/FR-454/S1}
- **GIVEN** an owner whose authorized keys hold a person's key, and rows `dev1-130` and `mac`
- **WHEN** the role converges, then converges again with `mac` removed
- **THEN** the file holds the person's key and `restrict` with `dev1-130`'s key, and not `mac`'s

### Requirement: `deployment/FR-455` - a client host names its check hosts
For `lagrange_loop_check_hosts` rows of `host` and `repos`, the converge
SHALL generate `/etc/lagrange/check-host.key` (ed25519, `0640`, the loop
group) when absent, print its public half, forward each push to a named
repository's mirror to `<host>:/srv/git/<repo>.git` with that key beside the
row's own `forward`, and write `/etc/lagrange/heavy-seats.exs` naming each
host as a seat of each of its repositories, with the check host's mirror
as the seat's `remote`.

#### Scenario: one check host for two repositories {#deployment/FR-455/S1}
- **GIVEN** a row `host: gate@178.172.172.255, repos: [lagrange, resher]`
- **WHEN** the role converges twice
- **THEN** the key exists once, both mirrors' post-receive forwards to the check host, the seats file names the host for both repositories, and the second converge changes nothing

#### Scenario: a row's forward key is a path, not a credential {#deployment/FR-455/S2}
- **GIVEN** a `lagrange_loop_repos` row with `forward` and `forward_key: /etc/lagrange/check-host.key`
- **WHEN** the declaration is checked
- **THEN** it passes


### Requirement: `deployment/FR-456` - the toolchain probe runs from the root directory
The `toolchain` role's probe that runs each pinned executable as each
account SHALL run it from `/`, so an account that cannot read the ansible
user's home still boots the BEAM.

#### Scenario: the probe does not inherit the ansible user's home {#deployment/FR-456/S1}
- **GIVEN** the `toolchain` role's task that runs each pinned executable as each account
- **WHEN** its arguments are read
- **THEN** it runs with `chdir: /`

### Requirement: `deployment/FR-457` - a new lane-gate seat answers before its first run
The converge SHALL leave the first lane-gate clone of each repository
checked out at the mirror's branch with its dependencies fetched and
compiled, so `lagrange-lane-gate REPO heavy seat` answers on a host that
has not run a gate yet.

#### Scenario: a fresh check host reports its seat {#deployment/FR-457/S1}
- **GIVEN** a loop host converged once, with a lane-gate row and no gate run since
- **WHEN** `lagrange-lane-gate REPO heavy seat --json` runs
- **THEN** it exits 0 with the seat's report
