## Why

On 2026-11-08 the owner decided the loop host gets two heavy seats. `lagrange-prepush` has one clone per account and refuses a second run while one is active, so a second prepush waits for the first, up to 40 minutes. A run also cannot be cancelled except by `systemctl --user stop`, which leaves `--wait` without an exit file.

## What Changes

- **An account holds `lagrange_loop_prepush_seats` prepush clones** (default 2): `~/prepush/<repo>`, `~/prepush/<repo>-2` and so on, each with the `server` remote.
- **`lagrange-prepush BRANCH [SHA]` takes the first seat without an active unit** and records it beside the log. With every seat busy it refuses and names the running units. `--wait` is unchanged.
- **`lagrange-prepush --cancel SHORTSHA`** stops the unit and writes exit code 130 so `--wait` returns.

## Non-Goals

- Changing `GATEHOUSE_HEAVY_RUNS` (`deployment/FR-257`) or the post-receive proof (`deployment/FR-258`).
- Queueing a start when every seat is busy.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-259` and `deployment/FR-261`. With one seat, `deployment/FR-256/S3` holds as written; with more, it holds when every seat is busy.

## Impact

- `packages/lagrange_host`: the `loop_host` role's defaults, `tasks/prepush.yml`, `prepush.env.j2` and `files/lagrange-prepush`.
- `docs/agents/gates.md` needs no change.

## Consumers

- Every `lagrange-prepush` caller, including `lagrange-green` from the mirror's post-receive hook.
  Cost: a second clone per account on disk and a second Docker peak side by side.
  Escape hatch: `lagrange_loop_prepush_seats: 1` restores one run at a time.
