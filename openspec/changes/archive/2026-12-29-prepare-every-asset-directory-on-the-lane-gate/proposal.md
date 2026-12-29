## Why

On 2026-11-22 a product's prepush through the lane gate on the CI host 217 exited 75 before any step ran. The environment preflight reported `apps/axonn_admin/assets/node_modules is missing` and the same for `apps/axonn_web/assets`.

- Each run of `lagrange-lane-gate` and `lagrange-prepush` cleans the clone with `git clean -fdxq -e deps -e _build ${assets:+-e "$assets/node_modules"}` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:581`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:810` and `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:170` on the base).
- Only the single directory of `LANE_GATE_ASSETS` (`PREPUSH_ASSETS`) is excluded and prepared with `npm ci` and the browser script (`deployment/FR-496`). The row's `assets` defaults to empty (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-gate.env.j2:16`).
- Axonn has two asset directories and its row on 217 sets none, so every clean deletes both `node_modules` and nothing reinstalls them.

## What Changes

- **The asset directories are found, not configured** (`deployment/FR-546`). They are the directory of every git-tracked `package-lock.json` in the clone, plus the row's `assets` when set.
- **The clean keeps each directory's `node_modules`.**
- **`npm ci` runs per directory**, when that directory's lock hash moved since the seat's last good run or its `node_modules` is gone, with a stamp per directory.
- **The browser install stays once per seat**, in the row's `assets` directory when set, else in the first directory whose lock names `playwright-core`.
- `lagrange-prepush` does the same for its clone.
- `lagrange-browser` takes `--npm-only`, which runs the `npm ci` step and stops.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-546` extends the row's asset preparation of `deployment/FR-496` to every directory of a tracked lock.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`, `lagrange-prepush`, `lagrange-browser`.
- Tests: `loop_host_lane_gate_assets_dirs_test.exs`, `loop_host_prepush_repos_test.exs`, beside `loop_host_lane_gate_assets_test.exs`.
- The CI host converges once to take the scripts.

## Non-Goals

- Removing the row's `assets` setting: it still names the browser directory and still works alone.
- Installing assets for a product that tracks no `package-lock.json`.

## Evidence

- Observed 2026-11-22 on host 217: the exit 75 and the two `node_modules is missing` lines above.
- `loop_host_lane_gate_assets_test.exs` covers the single-directory row today.
- `prepare-every-loop-host-clone-the-same-way` (approved, not started: its dependencies are open) moves every clone's preparation into one shared script. Its task 3.1 takes `asset_dirs` and `clean_clone` from both scripts and folds `deployment/FR-546` into `deployment/FR-515`. This change is the interim step: Axonn's prepush on host 217 runs now, not after that change.

## Consumers

- Axonn on host 217 (two asset directories, no row `assets`): its prepush through the lane gate runs. Cost: one `npm ci` per directory on the first run after a lock change. Escape hatch: none needed.
- Reelsberry and RESHER: a product with one `assets/` and a row `assets` sees the same preparation. A product with no tracked lock sees no change.
