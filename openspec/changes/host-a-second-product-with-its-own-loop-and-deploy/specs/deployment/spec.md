## ADDED Requirements

### Requirement: `deployment/FR-296` - a loop host serves the tenants its declaration lists

A repository whose `ops/host.exs` sets `kind: :loop_host` and whose inventory sets `lagrange_tenants` SHALL have `mix host.converge` run the host play and then the `loop` play on the same machine, in that order, from one `site.yml`, instead of refusing. Such a declaration that sets `lagrange_host` SHALL still be refused before any command runs. On a machine in the `loop` group exactly one profile file SHALL attach `/usr/bin/bwrap`, the loop's `<loop product>-bwrap`: the host play SHALL write, load and check no `<product>-bwrap` of its own there and SHALL leave the loop's file in place, and the `loop` play SHALL remove every other unowned profile file attaching `/usr/bin/bwrap`, a tenant's former `<tenant>-bwrap` included. A declaration without `lagrange_tenants` SHALL converge exactly as before.

#### Scenario: a loop host with a tenant row runs the host play, then the loop play {#deployment/FR-296/S1}
- **GIVEN** a `kind: :loop_host` declaration with a loop owner, one repository row and `lagrange_tenants` listing one tenant
- **WHEN** the plays are selected and `site.yml` is written
- **THEN** the plays are `[:host, :loop]`, and `site.yml` holds the host play for the `platform` group ahead of the loop play for the `loop` group

#### Scenario: a loop host is never another host's tenant {#deployment/FR-296/S2}
- **GIVEN** a `kind: :loop_host` declaration that sets `lagrange_host`
- **WHEN** `mix host.converge --dry-run` runs
- **THEN** it raises naming `lagrange_host`, and no `ansible-playbook` command runs

#### Scenario: the loop play keeps only its own bwrap profile {#deployment/FR-296/S3}
- **GIVEN** a loop host listing tenant `demo`, and unowned profile files `lagrange-loop-bwrap`, `demo-bwrap` and `other-bwrap` that attach `/usr/bin/bwrap`
- **WHEN** the loop play's AppArmor tasks run with foreign removal on
- **THEN** `lagrange-loop-bwrap` stays, and `demo-bwrap` and `other-bwrap` are removed

#### Scenario: the host play on a loop host writes no bwrap profile {#deployment/FR-296/S4}
- **GIVEN** a machine in the `loop` and `platform` groups holding the unowned files `lagrange-loop-bwrap` and a former `demo-bwrap`
- **WHEN** the host play's AppArmor profile tasks run for product `demo`
- **THEN** they write `demo-unshare` and no `demo-bwrap`, leave `lagrange-loop-bwrap` in place and pass, while on a machine only in `platform` they still write `demo-bwrap`

### Requirement: `deployment/FR-297` - a loop host's loop group is no tenant's account

A loop host declaration whose `lagrange_loop_group` equals the serving, build or cutover account name of a tenant its `lagrange_tenants` lists (`<tenant>`, `<tenant>-ci`, `<tenant>-deploy`) SHALL be refused before any command runs, naming the group and the tenant, so that no served release is a member of the group that writes the mirrors.

#### Scenario: a loop group named after a tenant is refused {#deployment/FR-297/S1}
- **GIVEN** a loop host declaration with `lagrange_loop_group: demo` and `lagrange_tenants` listing tenant `demo`
- **WHEN** `mix host.converge --dry-run` runs
- **THEN** it raises naming the group `demo` and the tenant `demo`, and no `ansible-playbook` command runs

#### Scenario: a loop group apart from every tenant converges {#deployment/FR-297/S2}
- **GIVEN** the same declaration with `lagrange_loop_group: loopers`
- **WHEN** `mix host.converge --dry-run` runs
- **THEN** it prints the `ansible-playbook` command and raises nothing

### Requirement: `deployment/FR-298` - a host's declaration lists extra inbound rules

The `firewall` role SHALL read `lagrange_firewall_inbound`, a list that defaults to empty, whose rows each carry `port`, `proto` (`tcp` or `udp`, `tcp` when absent), an optional `source` (an IPv4 or IPv6 address or CIDR, any source when absent) and a `comment`, and SHALL render each row into the input chain of `/etc/nftables.conf` right after the SSH row, as `ip saddr` for an IPv4 source and `ip6 saddr` for an IPv6 one, with the row's comment. An empty list SHALL render the input chain as before. A row without a port or with a proto other than `tcp` or `udp` SHALL fail the play before the ruleset is written, naming the row.

#### Scenario: the listed rows follow the SSH row {#deployment/FR-298/S1}
- **GIVEN** `lagrange_firewall_inbound` listing `{port: 3389, source: 130.17.24.252, comment: "RDP owner"}`, a `udp` row from `2001:db8::/32`, and a row with no source
- **WHEN** the role's `nftables.conf.j2` renders
- **THEN** the input chain holds, right after `tcp dport 22 accept`, `ip saddr 130.17.24.252 tcp dport 3389 accept comment "RDP owner"`, the `ip6 saddr 2001:db8::/32 udp dport` row and a `tcp dport` row with no `saddr`, and an empty list renders the chain unchanged

#### Scenario: a malformed row fails the play {#deployment/FR-298/S2}
- **GIVEN** a row with `proto: sctp`, or a row with no `port`
- **WHEN** the role's row check runs
- **THEN** the play fails with a message naming the row and the allowed `port` and `tcp or udp`

### Requirement: `deployment/FR-301` - a loop repository row sets its loop unit's environment

A `lagrange_loop_repos` row MAY carry `env`, a map of variable name to a one-line value. The `loop_host` role SHALL write it to `~/.config/lagrange/<row name>.env` of the loop owner, owned by the loop owner, mode `0640`, and SHALL point that repository's loop unit at the file through a drop-in `20-row-env.conf`, restarting a running unit with `watch` when either file changes. A row without `env` SHALL leave neither file. The loop rows check SHALL refuse, before any command and naming the row and the variable but never the value, an `env` that is not a map, a name that is no variable name or names a credential, a value that is not one line of text, and a URL value that holds a password.

#### Scenario: a row's env reaches its unit through a file only the owner reads {#deployment/FR-301/S1}
- **GIVEN** a `resher` row with `env` `RESHER_LOOP_PUSH: 1`, `MIX_TEST_PARTITION: _dev1` and a `LAGRANGE_LOOP_DATABASE_URL` without a password
- **WHEN** the role's env tasks run twice, then once for the row without `env`
- **THEN** the first run writes `~/.config/lagrange/resher.env` with one quoted line per variable, mode `0640`, owned by the account, and a drop-in whose `[Service]` reads it, the second run changes nothing, and the third removes both files

#### Scenario: a credential in a row's env is refused without its value {#deployment/FR-301/S2}
- **GIVEN** a row whose `env` holds `GITHUB_TOKEN`, `DB_PASSWORD`, a database URL with a password, a multi-line value, or a list instead of a map
- **WHEN** the loop rows check runs
- **THEN** it refuses naming the row and the variable, the message holds no value, and the env the RESHER loop needs passes

### Requirement: `deployment/FR-302` - a loop repository row fetches named urls from a mirror

A `lagrange_loop_repos` row MAY carry `git_insteadof`, a list of git urls. For each listed url the `loop_host` role SHALL make git of the loop owner and of every pool user fetch `<lagrange_loop_mirror_root>/<name>.git` instead, where `<name>` is the url's last path segment without `.git`, through one `url.<mirror>.insteadOf` file that each account's global git config includes. A converge with nothing changed SHALL change nothing, and a url no longer listed SHALL stop resolving to the mirror. The loop rows check SHALL refuse, before any command and naming the row, a `git_insteadof` that is not a list of urls, a url holding a password, and a url whose `<name>` is no repository row.

#### Scenario: a listed url resolves to the mirror of the repository it names {#deployment/FR-302/S1}
- **GIVEN** a `lagrange` row listing an `https://` url whose path ends in `/lagrange.git`, the loop owner `dev1` and the pool user `dev2`
- **WHEN** the role's rewrite tasks run, again unchanged, then with an scp-style `git@` url instead, then with no url
- **THEN** git of `dev1` and `dev2` resolves the url to `<mirror root>/lagrange.git`, the second run changes nothing, the third resolves only the new url to the mirror, and the fourth resolves neither

#### Scenario: a url naming no repository row is refused {#deployment/FR-302/S2}
- **GIVEN** a row whose `git_insteadof` lists a url naming `shop` with no `shop` row, a url with a password, a single string, or a number
- **WHEN** the loop rows check runs
- **THEN** it refuses naming the row, the message holds no password, and urls naming a repository row pass
