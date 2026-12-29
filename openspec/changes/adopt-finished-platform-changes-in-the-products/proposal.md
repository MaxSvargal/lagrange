## Why

Several finished platform changes kept one open task: a product takes the
pin and deletes its own copy of what the platform now does. The platform
side is on `main` and tested. The open task belongs to another repository,
so no lane of this one can finish it, and its change stays open
(`openspec/changes/archive/2026-12-29-seed-a-products-context-ranks/tasks.md:12`
is one of them).

The owner asked on 2026-12-29 to close such changes and to move what is
left into a separate change.

## What Changes

- Each task that a product's repository carries out (Axonn, Reelsberry,
  RESHER) moves here from the platform change that made it possible, and
  that change is archived (`verification/FR-10633`).
- A task keeps its text and names its source, `(from CHANGE N.M)`.

## Non-Goals

- Editing a product from this repository.
- Host converges and measurements: `verify-finished-changes-on-their-hosts`.

## Impact

- The products' repositories, each by its own change that names this one.
