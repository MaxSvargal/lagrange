## ADDED Requirements

### Requirement: `deployment/FR-1514` - a hand deploy sends exactly HEAD of a clean tree

`deploy.sh --push` SHALL refuse a checkout with changes `HEAD` does not hold, naming them and running nothing. From a clean one it SHALL send exactly `HEAD`, and the framework at the revision `mix.lock` pins. When the push target answers `sudo -n -l true` it SHALL converge the push tags before sending; when it does not it SHALL send without converging. A failed converge SHALL send nothing.

#### Scenario: a changed tree is refused {#deployment/FR-1514/S1}
- **GIVEN** a checkout with an untracked file and a modified tracked file
- **WHEN** `deploy.sh --push` runs
- **THEN** it exits non-zero naming both files, and converges and sends nothing

#### Scenario: a clean tree sends exactly HEAD {#deployment/FR-1514/S2}
- **GIVEN** a clean checkout with a framework dependency pinned in `mix.lock`
- **WHEN** `deploy.sh --push` runs against a target with sudo
- **THEN** the converge runs, then the checkout is sent, then the host half runs with `--host <HEAD>`
- **AND** the sent bundle's head is `HEAD` and the framework bundle's head is the pinned revision
- **AND** a framework checkout off the pin is refused before anything is sent

#### Scenario: a target with no sudo converges nothing {#deployment/FR-1514/S3}
- **GIVEN** a push target that refuses `sudo -n -l true`
- **WHEN** `deploy.sh --push` runs
- **THEN** no converge runs, the output names the target as having no root, and the deploy sends and runs the host half

#### Scenario: a failed converge sends nothing {#deployment/FR-1514/S4}
- **GIVEN** a converge that fails
- **WHEN** `deploy.sh --push` runs against a target with sudo
- **THEN** it exits non-zero naming the failed task and sends nothing

### Requirement: `deployment/FR-1515` - the cutover account's sudoers holds the unit operations and nothing wider

The cutover account's sudoers file SHALL grant, as root, exactly the `systemctl` unit operations `release.sh` runs, with no wildcard and no `ALL`; one root `systemd-run --scope` pinned to the build account's slice, user and group; and one entry running as the build account.

#### Scenario: the root unit operations are exact {#deployment/FR-1515/S1}
- **GIVEN** the sudoers file rendered for a product
- **WHEN** its root entries are read
- **THEN** the unit operations are exactly the list `release.sh` runs, none holding `*` or `ALL`

#### Scenario: the root scope is pinned to the build account {#deployment/FR-1515/S2}
- **GIVEN** the rendered file
- **WHEN** its `systemd-run` entries are read
- **THEN** there is one, pinned to `<product>-build.slice` and the build account's user and group

#### Scenario: one entry runs as the build account {#deployment/FR-1515/S3}
- **GIVEN** the rendered file
- **WHEN** its entries not running as root are read
- **THEN** there is exactly one, and it runs as the build account

### Requirement: `deployment/FR-1516` - a host action runs the installed deploy script

`host.deploy` and `host.rollback` SHALL run `deploy.sh` from `/usr/local/lib/lagrange/<product>/bin` on the host with `LAGRANGE_PRODUCT` set, and the workstation scripts SHALL be the package's own.

#### Scenario: deploy and rollback name the installed script {#deployment/FR-1516/S1}
- **GIVEN** a product with no `ops/host/deploy.sh`
- **WHEN** the host command for deploy and for rollback is built
- **THEN** each ends with the installed `deploy.sh` and its `--host` or `--rollback` flag, and sets `LAGRANGE_PRODUCT`
- **AND** the workstation `graders.sh` is the package's script with the product in its environment
