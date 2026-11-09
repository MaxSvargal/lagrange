## Why

Four package files name the old product units and links (`/usr/local/bin/axonn-as`, `axonn-status`, `axonn-drift.service`, `axonn-drift.timer`) under `old_names` window rows, so that a converge removes them from hosts converged before the rename. On staging the removal flip-flopped: the tenant play for a product called `axonn` removed the units its own play had just written, until guards were added (Lagrange 3940671d3, 9bab2c76c). A package that must reason about one product's name breaks "a package names no product", and the guard has to stay correct forever.

## What Changes

- **The cleanup moves to the product.** Axonn gets a product role that removes its pre-rename links and units once and writes a marker under its state directory; with the marker present it does nothing. A product may name itself.
- **The package forgets the old names.** The old-name tasks in `toolchain/tasks/as.yml`, `platform/tasks/status_reader.yml` and `drift/tasks/host.yml`, the `names` scenario's old-unit steps and `legacy_names_test.exs` are deleted, and their five `old_names` window rows fall.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: package roles name no product's old units.

## Impact

- `lagrange_host`: three task files lose their old-name tasks; `molecule/names` loses its old-unit prepare and verify steps; `test/legacy_names_test.exs` is deleted; `ops/baselines/old_names.tsv` loses five rows.
- Axonn: a `retire_old_names` role in `ops/ansible/roles`, declared in its `roles.exs`.

## Non-Goals

- The `base/tasks/old_names.yml` window, which `port-the-products-to-the-standard-connection` owns.
- Reelsberry, which never had the old names.

## Consumers

- Axonn staging is already clean; the role writes its marker on the next converge. A host not yet converged since the rename gets the cleanup from the product.
