## Why

Two findings of 2026-11-05 show the products learning about a breaking
framework change only after it lands:

- **Local `main` carries a commit that deletes two packages the
  products still use.** Commit e99f3aa0 ("Name the product's apps
  directory by Path.join") deletes `packages/lagrange_platform` and
  `packages/lagrange_fonts`. It is on local `main` and the lane branches,
  not on `origin/main`. Axonn and Reelsberry still depend on
  `lagrange_platform` (`axonn: apps/axonn/mix.exs:72`,
  `reelsberry: apps/reelsberry/mix.exs:40`), and dropping it there is
  `expire-compat-packages-in-one-change` task 2.1, an attended product
  edit. Pushing `main` today would break both products' next dependency
  update. `.githooks/pre-push` runs `mix prepush`, whose canary step
  reports a broken product and lets the push through
  (`ops/lib/canary.ex:68-69`, `testing/FR-295`). Nothing stops this
  push.
- **A change that fails products is filed as a plain change.**
  `Status` now fails a product whose change names a dangling
  `depends_on` (`verification/FR-1012`,
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/status.ex:58-66`).
  The package's CHANGELOG lists that under "Changes", not "Breaking"
  (`packages/gatehouse_openspec/CHANGELOG.md`). No product has a
  dangling dependency today (axonn, reelsberry and resher, checked
  2026-11-05), so nothing broke. But nothing would have told an owner
  why one did.

The lanes' claim that the removal of `Status.status_of/1` lacked a
Breaking entry is false: the entry is there, and no product calls the
function.

## What Changes

- **A push to `main` that removes a package a product still names is
  refused.** The refusal names the product, its file and line, and the
  commit. The check reads the products' `mix.exs` files and does not
  build them.
- **The canary names a missing Breaking entry.** When a product fails
  at the pushed head, the report lists each changed package whose
  CHANGELOG gained no Breaking line.
- **The dangling `depends_on` finding moves to Breaking** in
  `gatehouse_openspec`'s CHANGELOG.

## Non-Goals

- Making the canary's build result block a push. `testing/FR-295` keeps
  it a report, apart from the removed-package case.
- Editing Axonn or Reelsberry. Dropping `lagrange_platform` there is
  `expire-compat-packages-in-one-change` task 2.1, by the owner.
- Pushing local `main`. The push waits for the products.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: modifies `testing/FR-295`; adds `testing/FR-1026` and
  `testing/FR-1027`.

## Impact

- `ops`: `Ops.Canary` gains the removed-package check and the Breaking
  check, and `mix prepush`'s canary step refuses on the first.
- `packages/gatehouse_openspec/CHANGELOG.md`: one entry moves.

## Consumers

- axonn, Reelsberry: no edit. Their builds are protected from a removed
  package. Cost: none.
- RESHER: not in the canary file. Cost: none. Escape hatch: a person may
  still push with `--no-verify`. The refusal names what breaks.
