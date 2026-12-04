## Context

`deploy.sh` today: the push half runs on the workstation, converges, then pipes a bundle into an ssh shell that uses `sudo -n` for `install -d`, for `lagrange-as` and for the host half. The host half runs as root and switches to the build and cutover accounts with `lagrange-as`. `release.sh` already splits build and activate by account, and the cutover account's sudoers holds only unit operations.

## Decisions

### D1. The deployer group

The accounts role creates `<product>-deployers` and one sudoers file:
`%<product>-deployers ALL=(<product>-ci, <product>-deploy) NOPASSWD: ALL`. The admin adds an operator with `usermod -aG`. The hand-written grants on a host map onto this group, and converge replaces them.

Alternative: one rule per script. Refused: the build account runs `mix`, which runs any code, so a narrower rule buys nothing.

### D2. Converge owns the directories

Converge creates `/opt/<product>/build` owned by the build account, and `/var/lib/<product>/deploy/` owned by the cutover account for the lock and `deploys.log`. The push no longer runs `install -d`.

### D3. The root-owned bin

Converge copies `deploy.sh`, `deploy-lock.sh` and `release.sh` from the framework revision the product pins into `/usr/local/lib/lagrange/<product>/bin`, root-owned, mode 0755, and writes that revision to `REVISION` there. The push's remote half runs `sudo -u <product>-deploy /usr/local/lib/lagrange/<product>/bin/deploy.sh --host SHA`. The host half calls `release.sh build` from the build checkout as the build account (its harm stays in that account) and `release.sh activate` from its own directory.

When the checkout's framework revision differs from `REVISION`, the deploy goes on with the installed scripts and prints both revisions and that the admin's converge brings the new scripts. It refuses only when the installed scripts cannot read the release (a release format they do not know).

### D4. before_cutover

A step runs as the cutover account. A manifest entry may name `root_ops:`, `systemctl` operations the step calls with `sudo -n`; the accounts role appends them to the cutover rule.

### D5. Converge on push

`--push` tests `sudo -n true` on the host. With root it converges as today; without it, D3's message and the deploy goes on.

### D6. The gateway switch is a root step

`gateway-switch.sh` keeps running as root: it repoints `current`, restarts the unit, probes a launch, counts `starting` sandboxes through `postgres`, reads the serve account's cgroups and removes its socket, and every one of those needs root or another account. A manifest's `deploy:` list gains `root_steps:`, paths in the package like `before_cutover:`. The playbook writes them into `lagrange_cutover_root_steps`, converge installs their directories under `/usr/local/lib/lagrange/<product>/steps/` with the before_cutover steps, and the cutover sudoers rule grants each installed path as root. `gateway-upgrade.sh`, run as the cutover account, calls the installed switch through `sudo -n` with `--product`, `--held` and `--client` arguments, since sudo drops the environment. Under sudo the switch sources the installed bin, and refuses when `SUDO_USER` is not the named product's cutover account.

Alternatives: `current` owned by the cutover account plus `root_ops:` for the unit. Refused: the `psql` count, the cgroup reads and the socket removal still need root or the serve account, so each would need its own grant. A root oneshot unit the cutover account starts. Refused: its output and exit reach the deploy only through the journal and a status file.

## Risks

- Products whose `before_cutover` steps run as root today break until they declare `root_ops:`. The scan of Axonn and Reelsberry manifests is task 1.1.
- The first deploy after the pin needs the admin's converge (D2, D3); until then the old root path keeps working for the admin.

### The before_cutover steps today (task 1.1)

- Reelsberry: none. `ops/ansible/group_vars/all/extensions.yml` sets no `lagrange_deploy_steps`, so it deploys without root once converged.
- Axonn: one, `lagrange_hosting`'s `priv/bin/gateway-upgrade.sh` (its `after_build` step `gateway-build.sh` already runs as the build account). As root it calls `systemctl is-active` (needs no root) and, when the gateway must switch, `gateway-switch.sh`, which refuses any caller but root and then:
  - `systemctl restart`, `enable`, and `disable --now` of `ex-sandbox-gateway.service`, which `root_ops:` can grant;
  - repoints `/opt/axonn/gateway/current` (root-owned, 0755);
  - `runuser -u postgres psql` to count the sandboxes `starting`;
  - `/usr/local/bin/axonn-sandbox-launch probe`;
  - removes the gateway socket under `/run/user/<serve uid>/ex-sandbox/`;
  - `lagrange-as` to the build account for `gateway-plan.exs` when no `elixir` is on PATH.

  `root_ops:` covers only the unit operations. The rest needs the gateway's own change (task 3.2): `current` owned by the cutover account, and the probe and the `psql` count granted to it or moved into a unit the cutover account starts.

## Implementation notes

- The lock, `deploys.log` and the deploy outcome live in `/var/lib/lagrange/<product>/deploy/`, owned by the cutover account, mode 0755, not in `/var/lib/<product>/deploy/` (D2). `/var/lib/<product>` is 0750 and the serve account's on a host with several products, and the cutover account cannot join the `<product>` group, so it could not reach D2's path. 0755 keeps `deploys.log` readable by `lagrange-status` and the alert user. The old `/var/log/<product>/deploys.log` history stays where it is.
- `accounts.sh` is installed beside D3's three scripts, since the host half sources it from its own directory.
- The cutover account also gets `sudo -u <product>-ci` and one root rule, `systemd-run --scope` into `<product>-build.slice` as the build account, so the build keeps its slice without root (D3).
- The before_cutover steps run from `/usr/local/lib/lagrange/<product>/steps/<path>`: converge copies the directory of each declared step there, root-owned. A step in the build checkout is the build account's, so the cutover account must not run it from there (D4). As root (the path kept until the admin's converge) the steps run from the checkout as before.
- `root_ops:` is a key of a manifest's `deploy:` list, beside `before_cutover:`. The playbook generator writes `lagrange_cutover_root_ops` into `extensions.yml`, and the cutover sudoers template appends those operations.
- D5 probes with `sudo -n -l true`, which runs nothing as root, rather than `sudo -n true`.
- Until the admin's converge installs `/usr/local/lib/lagrange/<product>/bin`, the push says so and runs the checkout's host half as root, as today (Risks).
- The deployer group, its sudoers, the directories and the installed scripts are tagged `accounts_env` and `runtime`, so the converge a push runs installs them when the pusher has root.
- No release-format check: releases carry no format version, so D3's refusal has nothing to read yet.
- Axonn's `gateway-upgrade.sh` finds `lagrange_host`'s scripts through `LAGRANGE_HOST_BIN`, the installed bin deploy.sh passes to a step; the switch under sudo takes the installed bin of the product it names (D6).
- `lagrange-as` gains a branch for a caller other than root: it reaches the account through `sudo -n -u`, so the deploy scripts keep switching accounts only through it (`deployment/FR-076`). Its install task is tagged `accounts_env` and `runtime` with the deployer tasks. Until that converge, the push runs `lagrange-as` through root `sudo`, as today.
