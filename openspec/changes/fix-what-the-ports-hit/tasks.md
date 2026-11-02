## 1. Defects

- [x] 1.1 Leave the standalone migration out of a host product's paths. Verify: test keyed `testing/FR-920/S4`.
- [x] 1.2 Accept a `test` alias written as a function that passes `--no-start`, in the wiring check and the upgrader. Verify: tests keyed `testing/FR-920/S3` and `platform/FR-079/S2`.
- [x] 1.3 Treat a blank value as unset in `Lagrange.Product.Runtime`. Verify: test keyed `platform/FR-087/S3`.
- [x] 1.4 Add the doctor check of `SANDBOX_CREDENTIAL_KEY`. Verify: tests keyed `platform/FR-073/S4` and `platform/FR-073/S2`.
- [x] 1.5 Read currency and provider from the running product in `Lagrange.Billing.Payments`. Verify: test keyed `billing/FR-030/S3`.
- [x] 1.6 Delete `move_payments`. Verify: test keyed `platform/FR-102/S2`.

## 2. Rehearsal

- [x] 2.1 Let `mix host.converge --check` pass the flush on a fresh host. Verify: test keyed `deployment/FR-096/S4`, and `--check` on a fresh container reaches past `confinement`.
- [x] 2.2 Pin `ansible-core` in the Molecule run from `tools.pin`. Verify: test keyed `deployment/FR-096/S5`, and a Molecule run on the pin.
