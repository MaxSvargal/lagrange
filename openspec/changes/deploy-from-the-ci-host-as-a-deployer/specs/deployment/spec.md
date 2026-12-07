## ADDED Requirements

### Requirement: `deployment/FR-2223` - the CI host deploys as a deployer, not as the host admin

When `LAGRANGE_SSH_USER` is set, every remote step of the `host.*` tasks
SHALL log in to a product host as that account in place of the
inventory's `ansible_user`; unset or empty, the inventory's `ansible_user`
SHALL be used as before. The loop host role SHALL set
`LAGRANGE_SSH_USER` in the deploy service (`deployment/FR-1496`) to
`lagrange_loop_deploy_ssh_user` when that setting is not empty, and SHALL
set nothing when it is empty.

#### Scenario: a set account replaces the inventory's admin {#deployment/FR-2223/S1}
- **GIVEN** an inventory host `prod` at `10.0.0.1` with `ansible_user: admin`
- **WHEN** `mix host.deploy --host prod --dry-run` runs with `LAGRANGE_SSH_USER=deployer`, and again with it unset
- **THEN** the first run names only `deployer@10.0.0.1` as its ssh target and the second only `admin@10.0.0.1`

#### Scenario: the deploy service carries the account {#deployment/FR-2223/S2}
- **GIVEN** the loop host role's deploy service template
- **WHEN** it renders with `lagrange_loop_deploy_ssh_user: deployer`, and again with it empty
- **THEN** the first service sets `Environment=LAGRANGE_SSH_USER=deployer` and the second sets no `LAGRANGE_SSH_USER`
