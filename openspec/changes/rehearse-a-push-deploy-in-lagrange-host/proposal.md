## Why

The package's `deploy.sh` and `gateway-switch.sh` run on every product host, yet the only rehearsal of them on a real machine is Axonn's: `ops/ansible/molecule/push_deploy`, 555 lines (`molecule.yml` 34, `converge.yml` 169, `verify.yml` 336, `fixture.sql` 16). It calls the package's scripts through the hard-coded path `/opt/axonn/build/deps/lagrange/packages/...`. None of the package's ten Molecule scenarios under `packages/lagrange_host/priv/ansible/molecule/` runs either script, so a change to them that breaks a sealed release, the build account's ownership or the gateway's refusal on a failing probe is caught only when Axonn rehearses, and never for Reelsberry.

## What Changes

- **The package rehearses a push deploy** (`deployment/FR-315`): `push_deploy` joins the package's Molecule scenarios and runs with `mix host.rehearse push_deploy`. It ships the product's commit and the pinned framework as bundles, runs `deploy.sh --host <sha> --no-start` as the build account, and verifies the sealed release, ownership under the build account's tree, the gateway's refusal on a failing probe (`deployment/FR-091/S5`), the first switch, and that a second deploy leaves the gateway running (`deployment/FR-091/S1`).
- **Paths come from the host config.** The product directory, account names and script paths come from `ops/host.exs` through the variables the package's roles already read, so no line names a product.
- **The product keeps one hook:** an optional SQL fixture and the release module that loads it, as `lagrange_rehearsal_fixture` and `lagrange_release_module`. With them, the scenario loads the fixture into a scratch platform database and checks that setup migrated past it; without them, that step is skipped and said so.
- Axonn deletes `ops/ansible/molecule/push_deploy/` except its `fixture.sql`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: the package rehearses the push deploy it ships.

## Impact

- `packages/lagrange_host/priv/ansible/molecule/push_deploy/` (new), with its sudoers task taken from the accounts role rather than Axonn's `ci` role.
- `LagrangeHost.Molecule` passes the two hook variables when the product's `ops/host.exs` sets them.
- Axonn: deletes the scenario, keeps `fixture.sql` and names it in `ops/host.exs`.

## Non-Goals

- Moving the CI role (`roles/ci`): the residual SCR on `let-extensions-extend-the-host`.
- Changing `deploy.sh` or `gateway-switch.sh`.
- Running the scenario in a gate. It needs a Lima VM; it stays an operator or loop-host rehearsal, as Axonn's is today.

## Assumptions

- `deploy-every-product-with-the-framework-scripts` has made the package's `deploy.sh` the one every product deploys through, so it is the script this scenario rehearses.
- `encapsulate-the-sandbox-libraries` has shipped `gateway-switch.sh` in `lagrange_host` (its task 4.1 is checked on a lane).
- A product's scenario of the same name still wins over the package's (`LagrangeHost.Molecule.scenario/3`), so Axonn can keep its copy until it has rehearsed the package's once.

## Consumers

- Axonn's `ops/ansible/molecule/push_deploy/converge.yml` and `verify.yml` run this today.
  Cost: one scenario of about 500 lines with product paths replaced by host-config variables, and two optional variables.
  Escape hatch: a product's own `ops/ansible/molecule/push_deploy` overrides the package's.
- Reelsberry gains the rehearsal with no file of its own.
