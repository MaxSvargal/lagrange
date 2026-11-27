## ADDED Requirements

### Requirement: `deployment/FR-1499` — a member of the deployer group deploys without root

The accounts role SHALL create a deployer group per product whose sudoers rule lets a member run commands as the product's build and cutover accounts and as no other account. `mix host.deploy --push` and `mix host.rollback` SHALL complete for a member of that group with no root `sudo` call on the host.

#### Scenario: a deployer without root deploys {#deployment/FR-1499/S1}
- **GIVEN** a converged host and an ssh user in `<product>-deployers` whose `sudo -n true` fails
- **WHEN** `mix host.deploy --push` runs as that user
- **THEN** the release is built as the build account, activated as the cutover account and serving, and `deploys.log` names that user

#### Scenario: a deployer rolls back {#deployment/FR-1499/S2}
- **GIVEN** the same user and a host with a previous release
- **WHEN** `mix host.rollback` runs
- **THEN** the previous release serves, under the deploy lock, with no root call

#### Scenario: the push skips a converge it cannot run {#deployment/FR-1499/S3}
- **GIVEN** a product with `LAGRANGE_PUSH_TAGS` and a deployer without root
- **WHEN** `--push` runs
- **THEN** it prints that the roles were not converged and that the host admin converges them, and the deploy goes on

### Requirement: `deployment/FR-1500` — the build account cannot change what the cutover account or root runs

Every script the cutover account runs during a deploy or rollback SHALL be read from a root-owned directory that converge installs, `/usr/local/lib/lagrange/<product>/bin`, and never from the build checkout. A `before_cutover` step SHALL run as the cutover account; a root operation it needs SHALL be declared in the manifest and granted through the cutover sudoers rule.

#### Scenario: an edited script in the build checkout {#deployment/FR-1500/S1}
- **GIVEN** a converged host where the build account rewrites `deps/lagrange/packages/lagrange_host/priv/bin/release.sh` in its checkout
- **WHEN** a deploy runs
- **THEN** the cutover runs the root-owned copy, and the rewritten file runs only as the build account

#### Scenario: a before_cutover step that needs root {#deployment/FR-1500/S2}
- **GIVEN** a manifest whose `before_cutover` step declares `systemctl restart <product>-extra.service`
- **WHEN** converge runs, then a deploy
- **THEN** the cutover sudoers rule holds that operation, and the step runs as the cutover account and succeeds

#### Scenario: a before_cutover step that calls a root step {#deployment/FR-1500/S3}
- **GIVEN** a manifest whose `before_cutover` step calls a script the manifest declares under `root_steps:`
- **WHEN** converge runs, then a deploy as the cutover account
- **THEN** the cutover sudoers rule grants the installed copy of that script as root, the step runs it through `sudo -n` with its inputs as arguments, and makes no other root call
