## ADDED Requirements

### Requirement: `deployment/FR-570` - a read-only loop database role for the operator and the pool users

When `lagrange_loop_reader` names a role, the loop_host role SHALL make that Postgres role without LOGIN, without any attribute and in no other role, and give it CONNECT on the loop database `lagrange_loop_OWNER`, USAGE on schema `public`, SELECT on the tables of `public` and SELECT as a default privilege on the tables the loop owner creates later, and no other privilege: no INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, CREATE, no sequence right and no grant on another database. It SHALL grant the role by membership to the login role named for the loop operator and for each pool user that exists on the host, make that login role when absent (LOGIN, peer authentication, no password, no other attribute) and change no attribute of one that exists. With no role named it SHALL revoke the grants and drop the role.

#### Scenario: the reader holds connect and select only {#deployment/FR-570/S1}
- **GIVEN** `lagrange_loop_reader: lagrange_loop_reader` and owner `dev1`
- **WHEN** the role's reader tasks are read
- **THEN** the role is made `NOLOGIN,NOSUPERUSER,NOCREATEDB,NOCREATEROLE`, its database grant is `CONNECT` on `lagrange_loop_dev1`, its table grants and default privileges are `SELECT` only, and no task grants a write, DDL, sequence or `pg_read_all_data` right

#### Scenario: the members follow the account list {#deployment/FR-570/S2}
- **GIVEN** operator `loopops`, pool users `[dev2]` and a host where role `dev2` already exists with CREATEDB
- **WHEN** the role computes the members
- **THEN** the members are `loopops` and `dev2`, `dev2` is granted membership and keeps its attributes, `loopops` is made as a peer login with no password, and a pool user added later is a member on the next converge

### Requirement: `deployment/FR-571` - a pool user holds a narrow sudoers file, not a blanket rule

After `deployment/FR-1520` the loop_host role SHALL write, for each pool user, a sudoers file of its own, `NOPASSWD`, holding only `lagrange-as TARGET *` for each `TARGET` of `lagrange_loop_pool_sudo_targets` (default none) that exists on the host, validated with `visudo -cf`, rewritten whole on each converge so that it never holds a line for `ALL` commands, and absent when the list is empty. The role SHALL edit no other sudoers file. On each converge it SHALL read the files of `/etc/sudoers.d` and the members of group `sudo`, and print one `warn:` line for each pool user that holds an `ALL` command line in a file the role does not own or is a member of group `sudo`, without failing the converge. The removal of such a line and of the membership SHALL be a person step.

#### Scenario: the pool user's file holds only its targets {#deployment/FR-571/S1}
- **GIVEN** pool user `dev2`, targets `[dev1, ghost]` where `ghost` is unknown to `getent`, and an existing own file holding `dev2 ALL=(ALL:ALL) NOPASSWD: ALL`
- **WHEN** the role renders the file
- **THEN** it holds `dev2 ALL=(root) NOPASSWD: lagrange-as dev1 *` and no other line, and with targets `[]` the file is absent

#### Scenario: a blanket line elsewhere and group sudo are reported, not edited {#deployment/FR-571/S2}
- **GIVEN** pool user `dev2` in group `sudo`, and another file under `/etc/sudoers.d` holding `dev2 ALL=(ALL:ALL) NOPASSWD: ALL`
- **WHEN** the role's check runs
- **THEN** it prints a `warn:` line for the file line and one for the group, exits 0, and no file other than the role's own is changed
