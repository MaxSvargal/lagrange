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

## Risks

- Products whose `before_cutover` steps run as root today break until they declare `root_ops:`. The scan of Axonn and Reelsberry manifests is task 1.1.
- The first deploy after the pin needs the admin's converge (D2, D3); until then the old root path keeps working for the admin.
