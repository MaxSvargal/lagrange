## ADDED Requirements

### Requirement: `deployment/FR-477` - a converge of one role by its tag
`mix host.converge --tags TAGS` SHALL hand `--tags TAGS` to
`ansible-playbook` together with the extra variables the converge adds
itself, and its `--dry-run` SHALL name the roles of the play that the tags
select. The generated loop play run with `--tags access` SHALL run the
`access` role's tasks, its `sshd` tasks among them, and of every other role
only the tasks tagged `always`.

#### Scenario: a tag-scoped converge keeps the hardening flag {#deployment/FR-477/S1}
- **GIVEN** a loop host inventory whose `ansible_user` is `admin`
- **WHEN** `mix host.converge --dry-run --tags access` plans the play
- **THEN** its arguments hold `--tags access` and `-e lagrange_admin_verified=true`, and a plan note names the role `access`

#### Scenario: the loop play under the access tag {#deployment/FR-477/S2}
- **GIVEN** the loop play `mix lagrange.host.playbook` writes for a loop host
- **WHEN** `ansible-playbook --list-tasks --tags access` lists it
- **THEN** the listing holds the `access` role's sshd drop-in and its `sshd -T` read-back and no task of `base`, `toolchain`, `databases`, `confinement` or `loop_host` but the `always` ones
