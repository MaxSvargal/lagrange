## ADDED Requirements

### Requirement: `deployment/FR-478` - one fleet file derives every link between hosts

A fleet file SHALL be an Elixir map `%{hosts: [row]}`, each row holding `name` (the host's inventory name), `ssh` (`owner@address`, the account that owns the host's mirrors), `role` (`:loop` or `:check`), `products` (repository names), `dir` (its host repository, relative to the fleet file), and the public keys `host_key` and `fleet_key` when recorded. `LagrangeHost.Fleet.derive/2` SHALL give, for one host and from the rows alone:

- `forwards`: for each product, the hosts holding it in row order form a chain, and the host forwards the product's mirror to the next one, `<ssh>:/srv/git/<product>.git`;
- `authorized`: the `fleet_key` of each host that forwards to it or routes heavy runs to it, prefixed `restrict` on a check host and `restrict,command="git-shell -c \"$SSH_ORIGINAL_COMMAND\""` on a loop host;
- `peers`: the address and `host_key` of each host it forwards to or routes to;
- `seats`: for a loop host, the seats file text naming, per product it holds, each check host holding that product as a seat with the check host's mirror as its `remote`; none for a check host.

A row with a duplicate `name`, a `role` outside the two, or a missing `ssh` SHALL be refused, naming the row.

#### Scenario: a three-host chain {#deployment/FR-478/S1}
- **GIVEN** rows `dev` (loop: lagrange, resher), `check` (check: lagrange, resher) and `loop2` (loop: lagrange, axonn), each with a `fleet_key`
- **WHEN** each host's values are derived
- **THEN** `dev` forwards both products to `check`, `check` forwards lagrange to `loop2`, `loop2` forwards nothing; `check` authorizes `dev`'s key with `restrict`, `loop2` authorizes `check`'s key with the `git-shell` command

#### Scenario: a loop host's seats are the check hosts of its products {#deployment/FR-478/S2}
- **GIVEN** the rows of S1
- **WHEN** the seats of `dev`, `loop2` and `check` are derived
- **THEN** `dev`'s seats file names `check` for lagrange and resher, `loop2`'s names `check` for lagrange only, and `check` has none

#### Scenario: a malformed row is refused {#deployment/FR-478/S3}
- **GIVEN** a fleet with two rows named `dev`
- **WHEN** it is read
- **THEN** it is refused naming `dev`

### Requirement: `deployment/FR-479` - a host repository that names a fleet converges with its derived values

A host repository's `ops/host.exs` MAY name `fleet:`, a fleet file relative to the repository. Then `mix host.converge` SHALL find the inventory's host in the fleet, write its derived values as a variables file passed with `-e @FILE`, and fill `forward` and `forward_key` (`/etc/lagrange/fleet.key`) of each `lagrange_loop_repos` row that sets no `forward`. A host the fleet does not name, or a repository that also sets `lagrange_loop_check_hosts`, SHALL stop the converge before Ansible runs, naming the fleet.

#### Scenario: the converge carries the derived forward {#deployment/FR-479/S1}
- **GIVEN** a loop host repository naming a fleet in which it forwards lagrange, with rows `lagrange` (no `forward`) and `resher` (its own `forward`)
- **WHEN** `mix host.converge` plans the play
- **THEN** its arguments hold `-e @FILE`, and the file's `lagrange_loop_repos` gives lagrange the derived forward and fleet key and leaves resher's own forward

#### Scenario: a hand check-host row beside a fleet is refused {#deployment/FR-479/S2}
- **GIVEN** a host repository naming a fleet and setting `lagrange_loop_check_hosts`
- **WHEN** `mix host.converge` runs
- **THEN** it stops before Ansible, naming the fleet

### Requirement: `deployment/FR-480` - the loop host role installs the fleet's links

When `lagrange_fleet` is set, the `loop_host` role SHALL keep `/etc/lagrange/fleet.key` (ed25519, made once, the mirror owner's, the loop group's, `0640`) and its public half; write the derived `authorized` lines into one managed block of the loop owner's `~/.ssh/authorized_keys`, keeping the lines outside it; write each peer's host key into one managed block of `/etc/ssh/ssh_known_hosts`; write `/etc/ssh/ssh_config.d/lagrange-fleet.conf` using the fleet key for the peers' addresses; and write the seats file `/etc/lagrange/heavy-seats.exs` when the host has seats. A second converge SHALL change nothing.

#### Scenario: the links are installed once {#deployment/FR-480/S1}
- **GIVEN** an owner whose `authorized_keys` holds a person's key, and fleet values with one authorized line, one peer and seats
- **WHEN** the role's fleet tasks converge twice
- **THEN** the key exists, the person's key and the authorized line are in `authorized_keys`, the peer's host key is in the known hosts file, the ssh config names the peer with the fleet key, the seats file holds the seats, and the second converge changes nothing

### Requirement: `deployment/FR-481` - one command adds a host to the fleet

`mix host.fleet add NAME OWNER@ADDRESS --role loop|check --products A,B --dir PATH`, run in a host repository that names a fleet or with `--fleet FILE`, SHALL scan the host's ed25519 key, add the row to the fleet file, add `fleet:` to the new host repository's `ops/host.exs` when it names none, converge the new host, record the public half of its `/etc/lagrange/fleet.key` as the row's `fleet_key`, and then converge every other host in the fleet that shares a product with it, reporting one row per step. A name already in the fleet SHALL be refused before anything is written or run. A name that is not a host of the new host repository's inventory SHALL be refused the same way, naming the inventory's hosts.

#### Scenario: a check host joins two loop hosts {#deployment/FR-481/S1}
- **GIVEN** a fleet with loop hosts `dev` (lagrange) and `other` (axonn)
- **WHEN** `mix host.fleet add check gate@10.0.0.9 --role check --products lagrange --dir ../check` runs with scripted scans, converges and key reads
- **THEN** the fleet holds the `check` row with its host and fleet keys, `../check/ops/host.exs` names the fleet, `check` is converged, then `dev`, and `other` is not

#### Scenario: a name already in the fleet is refused {#deployment/FR-481/S2}
- **GIVEN** a fleet holding `dev`
- **WHEN** `mix host.fleet add dev ...` runs
- **THEN** it exits non-zero naming `dev`, and the fleet file is unchanged and nothing is scanned or converged

#### Scenario: a name the inventory does not hold is refused {#deployment/FR-481/S3}
- **GIVEN** a fleet and a new host repository whose inventory lists the loop host `check-9`
- **WHEN** `mix host.fleet add check ...` runs for that repository
- **THEN** it exits non-zero naming `check` and `check-9`, and the fleet file is unchanged and nothing is scanned or converged
