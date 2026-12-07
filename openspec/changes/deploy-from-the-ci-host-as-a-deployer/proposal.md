## Why

The CI host deploys a product's green `main` by itself
(`deployment/FR-1496`), but it logs in to the product host as the
inventory's `ansible_user`, which is the host admin with full sudo. Giving
the loop account that key hands every landed commit root on the production
host, including the other products, the backups and object storage. The
no-root deploy path already exists (`deployment/FR-1499`, `FR-1500`): a
member of the product's deployers group builds and cuts over as the
product's own accounts, and the converge is named for the admin. The CI
host only lacks a way to log in as such a member
(`packages/lagrange_host/lib/lagrange_host/inventory.ex:127`; see `## Evidence`).

## Evidence

- 2026-12-06 04:16, Reelsberry deploy `c3fe2043` from host 217 failed at
  the converge: `ansible-playbook exited 4`, unreachable, because the loop
  account holds no key for `max@130.17.18.224`. Axonn's deploy is not wired
  at all (task 2.1 of `deploy-a-products-main-after-its-green-landing`).
- `LagrangeHost.Inventory.address/3`
  (`packages/lagrange_host/lib/lagrange_host/inventory.ex:127`) builds the
  ssh target from `ansible_user` alone; nothing overrides it per caller.
- Owner, 2026-12-07: "we must be able to deploy from the development server
  to stage and production automatically; there are specifications for it."

## What Changes

- **The CI host's deploy logs in as a deployer (`deployment/FR-2223`).**
  `LAGRANGE_SSH_USER`, when set, replaces the inventory's `ansible_user` in
  the ssh target of every `host.*` remote step. The loop host role sets it
  in `lagrange-deploy.service` from `lagrange_loop_deploy_ssh_user`, empty
  by default, so nothing changes until a host names an account.

## Non-Goals

- No account or key provisioning on the product host: adding the CI
  host's account to the deployers group stays the admin's step.
- No change to the converge, which keeps the inventory's admin.

## Capabilities

### New Capabilities

- `deployment/FR-2223`: the CI host deploys as a deployer, not as the host
  admin.

## Impact

`packages/lagrange_host` (inventory address, loop host role defaults and
the deploy service template).

## Consumers

Axonn and Reelsberry, through the 217 loop host's deploy unit.
