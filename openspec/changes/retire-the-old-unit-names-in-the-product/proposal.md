## Why

Four package files name the old product units and links (`/usr/local/bin/axonn-as`, `axonn-status`, `axonn-drift.service`, `axonn-drift.timer`) under `old_names` window rows, so that a converge removes them from hosts converged before the rename. On staging the removal flip-flopped: the tenant play for a product called `axonn` removed the units its own play had just written, until guards were added (Lagrange 3940671d3, 9bab2c76c). A package that must reason about one product's name breaks "a package names no product", and the guard has to stay correct forever.

## What Changes

- **No product needs a cleanup.** On an Axonn host the `axonn-*` names are the tenant play's live per-product units, so nothing there is left to retire, and staging was already converged past the rename.
- **The package forgets the old names.** The old-name tasks in `toolchain/tasks/as.yml`, `platform/tasks/status_reader.yml` and `drift/tasks/host.yml`, the `names` scenario's old-unit steps and `legacy_names_test.exs` are deleted, and their five `old_names` window rows fall.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: package roles name no product's old units; FR-093/S3 checks an owner beside a guest instead of a rename from old names.

## Impact

- `lagrange_host`: three task files lose their old-name tasks; `molecule/names` loses its prepare step and its old-unit checks; `test/legacy_names_test.exs` is deleted; `ops/baselines/old_names.tsv` loses five rows.
- Axonn: none.

## Non-Goals

- The `base/tasks/old_names.yml` window, which `port-the-products-to-the-standard-connection` owns.
- Reelsberry, which never had the old names.

## Consumers

- Axonn staging is already clean. The loop host 130.17.17.61 was not checked (no ssh access); a stray `axonn-drift.timer` there would stay until removed by hand.
