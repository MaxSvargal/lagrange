## Context

`lagrange-lane-gate` checks a lane's tree out detached in a seat clone, cleans it, then runs `mix deps.get`, the browser preparer for the row's `assets`, and the gate in one unit. `lagrange-prepush --refresh` does the same for a queued prepush. The clean keeps `deps`, `_build` and one `node_modules`.

## Goals / Non-Goals

**Goals:** a product with any number of asset directories gets a working prepush on the lane gate with no row setting.

**Non-Goals:** see proposal.

## Decisions

### D1. Find the directories from the tracked locks

After the forced checkout, `git ls-files -z -- ':(glob)**/package-lock.json' package-lock.json` lists every tracked lock; the directory of each, with `.` for the root, is an asset directory. The row's `assets` is added when set. A name outside `[A-Za-z0-9._/-]` or holding `..` is skipped, as the row's is refused today. The list is computed from the checked-out tree, so a lane that adds or removes a lock is handled, and the restore after a run computes it from the base tree.

- **Rejected: a row list of directories.** It is the configuration this change removes, and every new product would hit the same exit 75.
- **Rejected: scanning for `node_modules`.** The clean has just deleted them.

### D2. The clean excludes each directory's node_modules

One `-e` per directory, `<dir>/node_modules`, anchored with a leading slash for the root.

### D3. npm per directory, the browser once

The unit's prepare step calls `lagrange-browser DIR STATE KEY HOME` for the browser directory and `lagrange-browser DIR STATE KEY-SLUG HOME --npm-only` for each other one, `SLUG` being the directory with `/` as `_`. The browser directory is the row's `assets` when set, else the first directory whose lock names `playwright-core`. Its key is unchanged, so a seat's existing stamps stay valid. `--npm-only` returns after the `npm ci` step, which already compares the lock hash with the stamp and the presence of `node_modules`.

- **Rejected: calling the full preparer for every directory.** It would check and install the browser once per directory.

## Reuse Record

- `lagrange-browser`: gains one argument value; its npm stamp logic is reused.
- The stubs of `loop_host_lane_gate_assets_test.exs` are reused.

## Enforcement

- `deployment/FR-546/S1` to `S3` in `loop_host_lane_gate_assets_dirs_test.exs`, `S4` in `loop_host_prepush_assets_dirs_test.exs`.

## Risks / Trade-offs

- A lock outside the product's own asset directories (a vendored one) gets an `npm ci` on its first run. A failed install is named in the log and the gate runs on, as for the row's directory.

## Migration Plan

Converge the CI host once.

## Open Questions

None.
