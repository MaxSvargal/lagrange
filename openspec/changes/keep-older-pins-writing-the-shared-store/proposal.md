## Why

Incident 2026-12-19: `packages/lagrange_loop/priv/repo/migrations/20261219080951_require_a_bound_on_every_hold.exs:21`
made `holds.until` NOT NULL in the shared loop store. The RESHER loop ran pin `c0faa90e6a`, whose
`Lagrange.Loop.Store.Hold` `place` does not set `:until`; every RESHER loop crashed at the insert (Postgrex 23502
`not_null_violation`, column `until`), its tasks were reaped "its loop ended failed" and RESHER closed 0 tasks for
hours. The host was mended by hand: `ALTER TABLE holds ALTER COLUMN until SET DEFAULT now() + interval '7 days'`.
The owner's task: fix the class, not the instance.

## What Changes

- **`coding-loop/FR-10460`: `holds.until` keeps a database default, `now() + 7 days`**, the backfill's `ELSE`
  branch, set by `migration_defaults` on `Lagrange.Loop.Store.Hold` and its generated migration
  `packages/lagrange_loop/priv/repo/migrations/20261219131032_default_a_holds_bound.exs`. The resource keeps
  `allow_nil? false`.
- **`coding-loop/FR-10462`: a loop store migration that adds or modifies a column to `null: false` without a
  `default:` is refused** by the store's test, unless the same or a later migration gives that column a default or
  the file carries `# every pin writes: REASON`.
- The rule is written in `packages/lagrange_loop/README.md`, "The shared store": expand first, contract only after
  every running pin carries the writer.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-10460 and coding-loop/FR-10462 (added).

## Non-Goals

- Checking the stores of other packages: they are not shared by loops on different pins.
- Reading a constraint or index added by `execute`: the incident's form was `modify ... null: false`.

## Metric

- `loop_store_not_null_migrations_without_default`: loop store migrations that make a column NOT NULL with no default and no marker: 1 now
  (`20261219080951_require_a_bound_on_every_hold.exs`), 0 after; the test keeps it at 0.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/store/hold.ex`: `migration_defaults` for `until`.
- `packages/lagrange_loop/priv/repo/migrations/20261219131032_default_a_holds_bound.exs` and its snapshot.
- `packages/lagrange_loop/test/keep_older_pins_writing_the_shared_store_test.exs`: the tests of this change.
- `packages/lagrange_loop/README.md`: the shared store rule.
