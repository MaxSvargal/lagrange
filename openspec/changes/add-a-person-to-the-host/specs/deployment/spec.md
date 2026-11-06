## ADDED Requirements

### Requirement: `deployment/FR-238` - one command adds a person who can reach only the loop

`mix host.person add NAME --key FILE --tenants T1,T2 [--approve T1]`,
run in a host repository (`deployment/FR-227`), SHALL refuse, naming
the reason and writing nothing, when NAME is not a valid login of at
most 32 lowercase characters, names a tenant, a service account or an
existing account that is not a declared person; when FILE is not one
public key of type `ssh-ed25519`, `ecdsa-sha2-nistp256` or `ssh-rsa`
of at least 3072 bits; when a tenant is not in `lagrange_tenants`; or
when an `--approve` tenant is not among `--tenants`. Otherwise it SHALL
write the row (name, keys, tenants, approve) to
`inventory/group_vars/all/persons.yml` `lagrange_persons`, appending the
key to an existing row of the same name, commit that file alone in the
host repository naming the person, and converge the `persons` role
only. The role SHALL create the account with a locked password, the
group `lagrange-persons`, and a root-owned key file where every key line
is `restrict,command="/usr/local/bin/lagrange-loop-gate"`, and SHALL
write the person's rights to `/etc/lagrange/persons.tsv`, one line per
tenant and right. The command SHALL then print, per tenant, the lines
that add the tenant's MCP server to Claude Code, Cursor and Codex, each
running `ssh -T NAME@HOST mcp TENANT`. It SHALL NOT push.

#### Scenario: a teammate is added {#deployment/FR-238/S1}
- **GIVEN** a host repository with tenants `resher` and `axonn` and an ed25519 key file
- **WHEN** the operator runs `mix host.person add ana --key ana.pub --tenants resher,axonn --approve resher`
- **THEN** `persons.yml` holds ana's row, one new commit changes only that file, the converge ran only the `persons` role, the account's key line starts with `restrict,command=`, `persons.tsv` holds `ana resher drive`, `ana resher approve` and `ana axonn drive`, and the output holds the three MCP setups for each tenant

#### Scenario: the account cannot open a shell {#deployment/FR-238/S2}
- **GIVEN** ana added as in S1
- **WHEN** ana runs `ssh ana@HOST` with no command, and then `ssh ana@HOST -L 5432:localhost:5432 mcp resher`
- **THEN** the first reaches the gate, which refuses with its usage and no shell, and the forward is refused by `restrict`

#### Scenario: bad rows are refused {#deployment/FR-238/S3}
- **WHEN** the operator runs `add` with a name equal to a tenant, a 2048-bit RSA key, a tenant not declared, or `--approve` naming a tenant outside `--tenants`
- **THEN** each run exits non-zero naming its reason, and the repository and host are unchanged

#### Scenario: a second machine {#deployment/FR-238/S4}
- **GIVEN** ana added as in S1
- **WHEN** the operator runs `add ana --key ana-laptop.pub --tenants resher`
- **THEN** ana's row holds both keys, her tenants are unchanged, and both keys reach the gate

### Requirement: `deployment/FR-239` - one command removes a person and every way in

`mix host.person remove NAME` SHALL refuse a name with no row. Otherwise
it SHALL delete the row, commit, and converge the `persons` role, which
SHALL end the account's sessions and processes, delete its key file,
its rights lines and the account with its home, and SHALL leave every
tenant's run events and answers that name the person unchanged. The
command SHALL print what it removed and SHALL NOT push.

#### Scenario: a teammate leaves while connected {#deployment/FR-239/S1}
- **GIVEN** ana added as in `deployment/FR-238/S1`, with a live MCP session to `resher`
- **WHEN** the operator runs `mix host.person remove ana`
- **THEN** the session ends, `ssh ana@HOST` is refused, `persons.tsv` has no line for ana, and `resher`'s run events still name ana where they did

#### Scenario: removing twice {#deployment/FR-239/S2}
- **WHEN** the operator runs `remove ana` again
- **THEN** it exits non-zero naming no such person, and nothing changes

### Requirement: `deployment/FR-240` - drift names every person the rows do not declare

The drift check (role `drift`) and `mix host.status` SHALL name every
member of `lagrange-persons` with no row, every key line in a person's
key file that its row does not hold, every key line without the
`restrict` forced command, any `.ssh/authorized_keys` in a person's
home, and every `persons.tsv` line that the rows do
not produce, and SHALL count them as drift. `mix host.person list`
SHALL print each row's name, key fingerprints, tenants and approve
tenants.

#### Scenario: a key added by hand {#deployment/FR-240/S1}
- **GIVEN** ana added as in `deployment/FR-238/S1`, then a second key line appended to her key file by hand
- **WHEN** the drift timer runs and the operator runs `mix host.status`
- **THEN** both name the extra key's fingerprint under ana as drift

#### Scenario: an account made by hand {#deployment/FR-240/S2}
- **GIVEN** an account `bob` added to `lagrange-persons` by hand
- **WHEN** the drift timer runs
- **THEN** it names `bob` as a person with no row

#### Scenario: a clean host {#deployment/FR-240/S3}
- **GIVEN** only persons added with `add`
- **WHEN** the operator runs `mix host.status`
- **THEN** it reports no person drift, and `mix host.person list` prints each row
