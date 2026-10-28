## Why

No bookkeeping kind fails on a stale row. A baseline row whose subject is
gone, or whose violation no longer exists, stays forever, and the next
violation of the same key slips in under it. That is how 1,035 `unused`
surface rows accumulated (`delete-the-unused-public-surface`), and why
axonn carries 14 `bytes.ceiling` rows for specs that moved to Lagrange.

Depends on: `report-complexity-ceilings` (its ceiling kind is covered).
Builds on the `package_surface` speed-up (axonn `db2d27645e`) and the
`claude/ops-dedupe` session (Lagrange `5873aba8`, moving graph and gate
glue into gatehouse); this change edits `Gatehouse.Bookkeeping`, which
neither touches.

## What Changes

- `Gatehouse.Bookkeeping.stale/3` takes a file's rows and the step's
  current measure, keyed as the kind keys them, and returns the rows that
  no longer hold:
  - a baseline row (an accepted violation) whose subject is gone or whose
    violation is gone;
  - a ceiling row whose path is gone.
- Every gatehouse step that reads a baseline or ceiling calls it and
  **fails** on a stale row, naming it with the fix (`--write`).
- `--write` drops stale rows and keeps every other row byte for byte.
- A ceiling with slack (above the measure) stays a ratchet: reported, and
  `--write` lowers it. It is not stale.
- Moved here: the stale-row rule `report-complexity-ceilings` (testing/
  FR-299/S3) and `delete-the-unused-public-surface` (testing/FR-303) each
  proposed for one kind.

## Non-Goals

- New measures. Each step keeps what it measures.
- Failing on ceiling slack.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-303` (a stale baseline or ceiling row fails
  the gate, for every kind).

## Impact

`packages/gatehouse/lib/gatehouse/bookkeeping.ex`, every step that reads a
baseline (`package_surface`, `graph`, `complexity`, `bytes`, `test.ceiling`
readers). Metric: stale rows across the three repos; ratchet: 0, held by
the gate.

## Consumers

- axonn: `adopt-the-complexity-report` drops its 14 stale rows; the pin
  bump runs every `--write` once.
- Reelsberry: the same `--write` pass at the pin bump.

Cost: one function, one call per step. Escape hatch: `--write`.
