## Why

A product's second operator cannot deploy without the host admin's root. `mix host.deploy` needs root in three places in `packages/lagrange_host/priv/bin/deploy.sh`:

- `--push` runs `mix host.converge` first, and converge runs `ansible-playbook` with `become`.
- The push's remote half (`packages/lagrange_host/priv/bin/deploy.sh:136` to `:148`) runs `sudo -n install -d` for the build checkout, `sudo -n lagrange-as` for each build command, and `exec sudo -n deploy.sh --host`, which takes the lock and runs the `before_cutover` steps as root.
- The `deploy.sh` root runs is read from `/opt/<product>/build`, which the build account owns. So whoever can run commands as the build account can make root run anything, and the build account is a path to root today, whoever deploys.

The pipeline split already exists: `release.sh build` runs as `<product>-ci`, `release.sh activate` as `<product>-deploy`, and the cutover account's sudoers holds only `systemctl` unit operations (`deployment/FR-098`). A deploy needs nothing more than those two accounts.

Reelsberry's operator question `OPEN-045`, answered by the host admin on 2026-11-25: "he must be able to deploy without trouble", with no root and no `su` for the developer. Chosen: B with C.

## Evidence

- `packages/lagrange_host/priv/bin/deploy.sh:131`: the push converges with `mix host.converge`.
- `packages/lagrange_host/priv/bin/deploy.sh:136`: `sudo -n install -d` for the build checkout.
- `packages/lagrange_host/priv/bin/deploy.sh:174`: `exec sudo -n env ... deploy.sh --host`, read from the build checkout.
- `packages/lagrange_host/priv/ansible/roles/accounts/templates/cutover.sudoers.j2`: the cutover account holds only `systemctl` unit operations.

## What Changes

- A deployer group per product. The accounts role grants it `sudo -u <product>-ci` and `sudo -u <product>-deploy`, and nothing as root. The admin adds an operator to the group; no other host change gives deploy rights.
- `deploy.sh --push` makes no root call. The remote half runs as the deployer: build commands through `sudo -u <product>-ci`, the cutover through `sudo -u <product>-deploy`. The build checkout and the lock and log files are made by converge, owned by those accounts.
- The deploy lock and `deploys.log` are taken and written by the cutover account, and each record names the ssh user who deployed.
- `before_cutover` steps run as the cutover account. A step that needs root declares its unit operation in the manifest, and converge adds it to the cutover sudoers rule.
- The scripts the cutover account runs (`deploy.sh` host half, `release.sh activate` and `rollback`, `deploy-lock.sh`) are installed by converge into a root-owned directory, `/usr/local/lib/lagrange/<product>/bin`, and run from there, never from the build checkout. `release.sh build` still runs from the checkout, as the build account.
- `--push` runs `host.converge` only when the caller has root on the host. Otherwise it says that the roles were not converged and who converges them, and deploys.

## Capabilities

### New Capabilities

### Modified Capabilities

- `deployment`: who may deploy, and what runs as root during a deploy.

## Impact

`packages/lagrange_host`: `priv/bin/deploy.sh`, `deploy-lock.sh`, `release.sh`; the accounts role (deployer group, sudoers, root-owned bin, build dir, lock dir); `host.deploy` and `host.rollback`; the push-deploy Molecule scenario. Products take it through a pin bump and one converge by the admin.

## Non-Goals

- Converge stays an admin operation.
- No change to how the cutover account's unit operations are listed for products without root steps.

## Assumptions

- The host admin runs one converge after the pin bump, which installs the group, the root-owned scripts and the directories.

## Consumers

- Reelsberry's second operator deploys through `packages/lagrange_host/priv/bin/deploy.sh` today only with the admin's root.
  Cost: a pin bump and one converge by the admin.
  Escape hatch: the admin keeps root and can deploy as today.
- Axonn deploys through the same script; its build account stops being a path to root.
  Cost: a pin bump, one converge, and `root_ops:` for any `before_cutover` step that needs root.
  Escape hatch: none needed; the admin's deploy works unchanged.

Decided 2026-11-25: approved by the operator, the host admin, who asked to start the work.
