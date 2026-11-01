## Why

`mix prepush` passed on a commit, and the push hook then failed the same commit in
`package_surface`. The step reads the product clones under `tmp/canary`, and the canary step
of the run before it writes them from each product's `main`. So the verdict on one tree
changed with what an earlier run left on disk and with what a product pushed. A fresh
worktree passes once and fails from then on, and a push in Reelsberry stops every Lagrange
landing.

Measured on tree `e44ff055`:

| `tmp/canary` holds | `package_surface` before | after |
|---|---|---|
| nothing | passes | passes |
| axonn and reelsberry `7074cd7` | fails, `dead migration_paths/0` | passes, reported |
| axonn and reelsberry `7074cd7~1` | passes | passes |
| reelsberry alone | fails on 1382 rows | passes, reported |
| axonn alone | fails, `Product.Info.sources/1` | passes, reported |

`2d73b77c`, `455d7e9b` and `199236b0` each patched a symptom of this.

## What Changes

- The rows that fail `package_surface`, stale ones and unhidden own-package ones, are judged
  from the tree alone. A row only a product checkout contradicts is reported.
- `--write` and the reported rows still read the products, so a run with clones can record
  what they call.
- `LagrangeTestKit.migration_paths/0` moves from a `dead` row to a `product` row. The starter's
  test helper and Reelsberry's call it, and the row holds with or without a clone.

## Non-Goals

- Pinning `ops/canary.exs`, the canary's ordering and its ledger, which
  `stop-the-gates-reporting-green` owns.
- `old_names` reading an untracked file. A log written into the root of a checkout is its
  author's to move.

## Impact

`packages/gatehouse` (`Gatehouse.PackageSurface`), `packages/lagrange_test_kit/surface.baseline`.
A product row whose product stopped calling it stays in the baseline until a `--write` with the
clones present, and each run with clones reports it until then.

## Consumers

A product running `package_surface` with `products:` set no longer fails on what its checkouts hold.
Cost: none to adopt. Escape hatch: none needed; the rows are still reported.
