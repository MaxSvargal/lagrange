## Why

Reelsberry runs the kernel and its own programs, without `lagrange_hosting`.
Lagrange's derived playbook cannot converge or deploy it as shipped: the
kernel roles still assert hosting's maintenance lines, probe hosting's
sandbox and TLS ask, need accounts no kernel role creates, and
`host.deploy` needs an `ops/host/deploy.sh` that Lagrange does not ship.
Reelsberry carries group_vars and env-file workarounds for each gap.

## What Changes

- **Kernel accounts.** The `accounts` role creates the build
  (`<product>-ci`) and cutover (`<product>-deploy`) accounts and writes
  `/etc/<product>/accounts.env`; `axonn_accounts` has a default per product.
  **BREAKING** for a product whose inventory overrides
  `axonn_service_accounts`: the list now carries build and cutover.
- **Extension vars.** A `roles.exs` manifest may declare `vars:`; the
  playbook generator writes them into `group_vars/all/extensions.yml`.
  The manifest is read as literals, not evaluated.
- **Hosting checks move to hosting.** The maintenance and idle-stop env
  asserts, the ExSandbox capability check, the slot's internal TLS ask,
  and caddy's ask lines run only when the extension's vars turn them on.
  **BREAKING**: a product's env template no longer needs the
  `AXONN_SANDBOX_REAP_RECLAIM`, `AXONN_RUN_HISTORY_COMPACTION_ENABLED` and
  `AXONN_IDLE_STOP_ENABLED` lines unless it registers hosting.
- **Readiness.** A slot is ready when `/_axonn/serving` answers; the
  internal ask is checked only when the slot env names one.
  `release.sh` probes a sandbox only when the host carries
  `axonn-probe@.service`, and checks the edge's ask only when
  `AXONN_EDGE_ASK` is set.
- **A generic deploy script.** `lagrange_host` ships `priv/bin/deploy.sh`;
  `host.deploy` runs it, with `LAGRANGE_PRODUCT` exported, when the product
  has no `ops/host/deploy.sh`.
- **Every product's objects.** The objects sync and the backup key's read
  grant cover each product's assets bucket; the deploy alert silence covers
  each product.
- **Defaults.** `axonn_alert_escrow` defaults to the platform escrow file.
  The starter writes `config/prod.exs` with `Swoosh.ApiClient.Req`.
- **Parallel rehearsals.** Each molecule run gets its own container name
  and ssh port and removes only its own container.

## Non-Goals

- Changing what a converge does on axonn's host beyond the account file's
  header and the gates above, which hosting's vars keep on.
- Editing Reelsberry. Its workarounds become removable; removing them is
  its own change.
- Porting axonn's `--gateway` deploy mode to the generic script.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-098`. A product without hosting
  converges and deploys with the derived playbook.

## Impact

`packages/lagrange_host` (roles, `priv/bin`, molecule, playbook generator,
`host.deploy`), `packages/lagrange_hosting` (manifest vars, scenarios),
the kernel starter templates.

## Consumers

- `ops/ansible/inventory/group_vars/all/accounts.yml` in Reelsberry: the
  workaround these defaults replace.
- axonn: production, with hosting's vars keeping its checks on.

Cost: one manifest key, a deploy script, defaults in six roles. Escape
hatch: a product keeps its own `ops/host/deploy.sh` and overrides any
default in its inventory.
