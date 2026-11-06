## ADDED Requirements

### Requirement: `deployment/FR-238` - one command adds a person who can reach only the loop

`mix host.person add NAME --key FILE [--name FULL_NAME --email ADDRESS]
--tenants T1,T2 [--approve T1] [--shell]`, run in a host repository
(`deployment/FR-227`), SHALL refuse, naming the reason and writing
nothing, when NAME is not a valid login of at most 32 lowercase
characters, names a tenant, a service account or an existing account
that is not a declared person; when FILE is not one public key of type
`ssh-ed25519`, `ecdsa-sha2-nistp256` or `ssh-rsa` of at least 3072
bits; when a tenant is not in `lagrange_tenants` or has no `loop:`
block; when an `--approve` tenant is not among `--tenants`; when a new
person lacks `--name` or `--email`; or when the resulting rows fail the
checks of `deployment/FR-244`. Otherwise it SHALL write the person row
(account and keys) to `inventory/group_vars/all/persons.yml`
`lagrange_persons`, appending the key to an existing row of the same
name, and, for a new person, one rights row per tenant in that tenant's
`loop: persons:`, in the format `deployment/FR-244` reads, with
`approve: true` for each `--approve` tenant and `shell: true` on every
row when `--shell` is given. It SHALL commit those two files alone in
the host repository naming the person, converge the `persons` role,
then the `loop_access` tasks of `deployment/FR-244`, and nothing else.
The `persons` role SHALL create the account with a locked password in
the group `lagrange-persons`, and install each key with the key options
`deployment/FR-244` gives in a root-owned key file outside the
person's home. The command SHALL then print, per tenant, the lines that
add the tenant's MCP server to Claude Code, Cursor and Codex, each
running `ssh -T NAME@HOST lagrange-loop TENANT`. It SHALL NOT push.

#### Scenario: a teammate is added {#deployment/FR-238/S1}
- **GIVEN** a host repository with tenants `resher` and `axonn`, each with a `loop:` block that lists an approver, and an ed25519 key file
- **WHEN** the operator runs `mix host.person add ana --key ana.pub --name "Ana Example" --email ana@example.org --tenants resher,axonn --approve resher`
- **THEN** `persons.yml` holds ana's row, both tenants' `loop: persons:` hold her rights row with `approve: true` on `resher`'s only, one new commit changes only `persons.yml` and `tenants.yml`, the converge ran only the `persons` role and the `loop_access` tasks, her key line carries the key options of `deployment/FR-244`, both tenants' rights files list her, and the output holds the three MCP setups for each tenant

#### Scenario: the account reaches only the wrapper {#deployment/FR-238/S2}
- **GIVEN** ana added as in S1
- **WHEN** ana runs `ssh ana@HOST` with no command, and then `ssh ana@HOST -L 5432:localhost:5432 lagrange-loop resher`
- **THEN** the first gets the wrapper's usage and no shell, as `deployment/FR-244/S5` gives, and the forward is refused

#### Scenario: bad rows are refused {#deployment/FR-238/S3}
- **WHEN** the operator runs `add` with a name equal to a tenant, a 2048-bit RSA key, a tenant not declared, a tenant with no `loop:` block, a new person without `--email`, or `--approve` naming a tenant outside `--tenants`
- **THEN** each run exits non-zero naming its reason, and the repository and host are unchanged

#### Scenario: a second machine {#deployment/FR-238/S4}
- **GIVEN** ana added as in S1
- **WHEN** the operator runs `add ana --key ana-laptop.pub --tenants resher`
- **THEN** ana's row holds both keys, her rights rows are unchanged, and both keys reach the wrapper

#### Scenario: a shell is granted only when asked {#deployment/FR-238/S5}
- **GIVEN** the repository of S1
- **WHEN** the operator runs `add ivan --key ivan.pub --name "Ivan Example" --email ivan@example.org --tenants resher --shell`
- **THEN** ivan's rights row in `resher` holds `shell: true`, his key line carries the shell options of `deployment/FR-244`, `ssh ivan@HOST` opens a shell, and ana's key line is unchanged

### Requirement: `deployment/FR-239` - one command removes a person and every way in

`mix host.person remove NAME` SHALL refuse a name with no row, and a
removal that would leave a tenant's `loop:` block with no approver,
naming the tenant. Otherwise it SHALL delete the person row and the
person's rights rows in every tenant, commit those two files, converge
the `loop_access` tasks of `deployment/FR-244` and then the `persons`
role, which SHALL end the account's sessions and processes, delete its
key file and the account with its home, and SHALL leave every tenant's
run events and answers that name the person unchanged. The command
SHALL print what it removed and SHALL NOT push.

#### Scenario: a teammate leaves while connected {#deployment/FR-239/S1}
- **GIVEN** ana added as in `deployment/FR-238/S1`, with a live MCP session to `resher`
- **WHEN** the operator runs `mix host.person remove ana`
- **THEN** the session ends, `ssh ana@HOST` is refused, no tenant's rights file or sudoers drop-in names ana, and `resher`'s run events still name ana where they did

#### Scenario: removing twice {#deployment/FR-239/S2}
- **WHEN** the operator runs `remove ana` again
- **THEN** it exits non-zero naming no such person, and nothing changes

#### Scenario: the last approver {#deployment/FR-239/S3}
- **GIVEN** ana the only approver in `resher`'s `loop:` block
- **WHEN** the operator runs `remove ana`
- **THEN** it exits non-zero naming `resher`, and the repository and host are unchanged

### Requirement: `deployment/FR-240` - drift names every person the rows do not declare

The drift check (role `drift`) and `mix host.status` SHALL name every
member of `lagrange-persons` with no person row, every key line in a
person's key file that its row does not hold, every key line whose
options differ from those `deployment/FR-244` gives the account, any
`.ssh/authorized_keys` in a person's home, every account a tenant's
rights file lists that has no person row, and every capability owner's
email that a tenant's loop names as unmatched (`coding-loop/FR-175`),
read from that loop's `status --json` through the tenant's entry script
as its loop account, and SHALL count them as drift. `mix host.person list` SHALL print each row's name, key
fingerprints, tenants, approve tenants and shell grant.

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

#### Scenario: an owner with no account here {#deployment/FR-240/S4}
- **GIVEN** a tenant `resher` whose product names `olga@x` an owner of `billing`, and no rights row of `resher` with that email
- **WHEN** the drift timer runs
- **THEN** it names `olga@x` under `resher` as an owner with no rights row
