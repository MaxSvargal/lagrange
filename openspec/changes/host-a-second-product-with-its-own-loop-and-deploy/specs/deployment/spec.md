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
