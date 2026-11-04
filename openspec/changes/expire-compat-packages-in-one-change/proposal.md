## Why

Two compatibility packages are still in Lagrange, and the gate cannot see
either one.

- `lagrange_platform` has no code. It depends on `lagrange_kernel`,
  `lagrange_billing`, `lagrange_storage` and `lagrange_resource`
  (`packages/lagrange_platform/mix.exs:37` to `:40`). It holds 548 lines of
  tenancy export tests that need all of them. It has no removal date
  (`packages/lagrange_platform/README.md:3`).
- `lagrange_fonts` says "Removed after 2026-12-31" in its `mix.exs`
  description (`packages/lagrange_fonts/mix.exs:16`). No product depends on
  it.

`Gatehouse.Deprecations` reads only `@deprecated`, `@doc deprecated:` and
`@moduledoc deprecated:` (`packages/gatehouse/lib/gatehouse/deprecations.ex:2`).
A package-level date is never reported.

Both canary products name `lagrange_platform` beside the packages it
re-exports. See axonn `apps/axonn/mix.exs:72` and reelsberry
`apps/reelsberry/mix.exs:40`. reelsberry does not list `lagrange_billing`.
Lagrange already ships upgraders that `mix lagrange.upgrade` runs
(`platform/FR-075`), and the canary builds both products at HEAD
(`ops/canary.exs:2`, `testing/FR-295`). Everything needed to remove a
package in one change already exists. Nothing joins it up.

Depends on: none.

## What Changes

- `Gatehouse.Deprecations` also reads each package's `mix.exs`
  description. A package described as deprecated or as a compatibility
  package is reported past its `Removed after` date, and also when it has
  no date.
- `mix lagrange_kernel.upgrade` rewrites a product's `{:lagrange_platform, ...}`
  into the packages it re-exported that the product does not already list,
  and drops the line. It rewrites `{:lagrange_fonts, ...}` into
  `{:lagrange_site, ...}`.
- In the same change, the canary builds both products on the upgraded
  `mix.exs`, the tenancy export tests move to `lagrange_kernel`'s test tree,
  and both packages are deleted.

## Non-Goals

- A general package removal framework. Two packages do not justify one
  (ADR 0012, three uses).
- Removing the other 2026-12-31 deprecations, such as
  `lagrange_gen/lib/mix/tasks/lagrange.install.ex:6` and
  `lagrange_kernel/lib/lagrange/platform_config.ex:98`. The existing report
  already covers them.
- Making the canary block a push (`testing/FR-295`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-947` (a package's removal date is reported).
- `platform`: adds `platform/FR-125` (a pin bump moves a product off a
  removed package).

## Impact

- `packages/gatehouse`: `Deprecations` reads `packages/*/mix.exs`.
- `packages/lagrange_kernel`: its upgrader gains a dependency rewrite.
- `packages/lagrange_platform` and `packages/lagrange_fonts` are deleted,
  with their rows in `ops/layers.exs:66` and `:86`.
- Products: the next `mix lagrange.upgrade` edits `mix.exs`. **BREAKING**
  for a product that bumps its pin by hand without the upgrade task.

## Consumers

- axonn: `apps/axonn/mix.exs:72`, where the line is dropped. It already
  lists kernel, billing and storage.
- reelsberry: `apps/reelsberry/mix.exs:40`, where the line is dropped and
  `lagrange_billing` is added unless the owner drops billing.

Cost: one upgrader clause and one more input for `Deprecations`. Escape
hatch: a product that does not run the upgrade task keeps its old pin.
