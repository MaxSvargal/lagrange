## Why

The watch picks up new loop code on its next tick, but the loop's
database is migrated only by `mix lagrange.loop setup`. When a landed
change adds a migration, the watch runs code that reads columns the
database does not have yet, and every tick fails until a person runs
`setup` by hand (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1753`). Nothing tells the person which command fixes it.

## Evidence

- 2026-12-01, host 217, Axonn loop: after the pin bump to 5b4e0137f9 the
  watch failed every tick with `column l0.code does not exist`. The
  2026-11-25 migrations of `packages/lagrange_loop/priv/repo/migrations`
  had never run there. Three changes sat stopped and seven answers went
  undelivered for hours. `mix lagrange.loop setup` applied the migrations
  and the loop resumed at once.
- `deliver-every-landed-fix-to-its-hosts` (approved) restarts hosts on new
  code but names no database step.

## What Changes

- Every loop command that starts the repo (`start_repo/0` in
  `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`) runs the
  pending migrations under the existing `DbWait.migration_lock/1` before
  it reads, the way `setup` does, so new code never meets an old schema.
- A migration that fails leaves the watch waiting with one person item
  naming the migration, its error and `mix lagrange.loop setup`, instead
  of a crash on every tick.
- `status` names pending migrations, if any.

## Non-Goals

- Rolling a migration back on a code rollback.
- Migrating product databases; this is the loop's own database only.
