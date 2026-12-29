## Why

Gates fail late, or fail as code, for inputs that a check of seconds would
have named. The failure catalog of 2026-11-13 counts 128 precommit errors
in unprepared checkouts, 44 of them "the dependency is not available"
(kind 5), and 6 host runs with runtime dependencies missing: 2026-11-06,
11-07, 11-12, and runs 2 and 4 of 11-13 (kind 6). The RESHER browser tier
lacked its Playwright browser twice on 2026-11-13, once in a scratch seat
and once on the host (decision rows 722 and 735). Batch `1113d` went red
after 20 minutes of gate in step `affected` on two lane bugs: a script
committed with mode 644 (`render-roles.py`) and a test that assumed no stamp
file (row 744). Both were cheap to find; the first is a static fact of the
tree.

`say-which-lane-setup-step-is-missing` (`testing/FR-1212`) checks `deps`
against `mix.lock` and that `node_modules` exists. `gates/FR-016`
(`mix gatehouse.doctor`) checks executables, Docker, ports and disk, but is
a separate command no gate runs. `testing/FR-1076` checks Docker before the
Docker tier. No check covers the browser revision, the database, the lock
file's hash against `node_modules`, or a script's mode, and a gate shows its
first failure only at its end.

## What Changes

- **A seconds-long preflight as step 0** (`testing/FR-1236`). Before any
  step, `prepush` and a host seat run check, besides `testing/FR-1212`: the
  `package-lock.json` hash against the one `npm ci` recorded in
  `node_modules`, the Playwright browser revision the installed package
  needs, the test database reachable, free disk over the floor, and the
  `mise.toml` pins (`gates/FR-016`). A gap ends the run as `environment`,
  exit 75, naming each item and its repair command, within 10 seconds.
- **A mode check among the static steps** (`testing/FR-1237`): a tracked
  file that starts with `#!` and is not mode 100755 fails the static tier,
  which runs before the test tiers start.
- **The first red is published at once** (`testing/FR-1238`). Under
  keep-going, the first failing step prints its findings and appends a
  `step_red` row the moment it ends; `affected` runs the test files the
  diff changed before the tests they reach.

## Non-Goals

- Installing anything. The preflight names the repair; seat preparation is
  `prepare-a-products-browser-tier-on-a-loop-host` (`deployment/FR-358`) and
  draft `prove-and-stage-a-products-main-on-the-platform`.
- Reordering steps by measured rate; that is `testing/FR-1219`.
- Stopping at the first failure; keep-going stays (`gates/FR-019`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1236` to `FR-1238`.

## Impact

- gatehouse: the preflight in `Gatehouse.Gates` before the first step,
  reusing the checks of `testing/FR-1212` and `mix gatehouse.doctor`; a
  `shebang_mode` static step; the `step_red` event and the `affected` order.
- lagrange_ops: the Lagrange step list puts `shebang_mode` in its static
  tier.
- Depends on `say-which-lane-setup-step-is-missing`,
  `run-every-gate-in-one-reference-environment` and
  `report-every-failure-in-one-run`.
