## 1. Package

- [ ] 1.1 Write `deployment/FR-315/S1` and `S2` in `packages/lagrange_host/test/push_deploy_scenario_test.exs`, rendering the scenario for two fixture products. Verify both fail before the scenario exists. Oracle: S1 passes when any rendered line holds `axonn`.
- [ ] 1.2 Copy this change's `evidence/axonn-push-deploy/{molecule.yml,converge.yml,verify.yml}` (Axonn's scenario as committed at `axonn@0b9ecfdd9:ops/ansible/molecule/push_deploy/molecule.yml`, `axonn@0b9ecfdd9:ops/ansible/molecule/push_deploy/converge.yml` and `axonn@0b9ecfdd9:ops/ansible/molecule/push_deploy/verify.yml`; `files/fixture.sql` stays the product's, D2) to `packages/lagrange_host/priv/ansible/molecule/push_deploy/`, replace every product path with design D1's variables, drop the `ci` role for the accounts role's sudoers, and add D2's hook to `LagrangeHost.Molecule.run/3`. Verify 1.1 passes. Oracle: `git grep -n 'axonn\|Axonn' -- packages/lagrange_host/priv/ansible/molecule/push_deploy` is empty.

## 2. Rehearse

- [ ] 2.1 {person: person/002-rehearse-push-deploy-on-lima.md} Run `mix host.rehearse push_deploy` from Axonn with its own scenario renamed away, on a Lima VM. Verify the verify play passes and its task list matches Axonn's scenario's. Oracle: a run with `gateway-switch.sh` stubbed to switch on a failing probe fails at `deployment/FR-091/S5`. {no-behavior: rehearsal run}

## 3. Products (after the pin)

- [ ] 3.1 Axonn: set `rehearsal:` in `ops/host.exs` to its `fixture.sql` and `Axonn.Release`, delete `ops/ansible/molecule/push_deploy/` except the fixture. Verify `mix host.rehearse push_deploy` in Axonn and `mix precommit`. Oracle: the run reports the fixture step as run, not skipped.
- [ ] 3.2 Reelsberry: take the pin and rehearse once. Verify the run passes and reports the fixture step as skipped. {no-behavior: rehearsal run}

## 4. Gates

- [ ] 4.1 `mix precommit`, the `lagrange_host` suite and `mix openspec.check` are green. {no-behavior: gate runs}
