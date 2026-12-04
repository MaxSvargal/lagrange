## Why

`Lagrange.Product.Upgrade`
(`packages/lagrange_kernel/lib/lagrange/product/upgrade.ex`, 1,202 lines,
24 public functions, MEASURED 2026-11-24) holds two things. Its first 459
lines and its last 97 (`packages/lagrange_kernel/lib/lagrange/product/upgrade.ex:32-459`, `:1106-1202`) are a generic
step interface: `run/5` keys each step to a framework commit, and the
`rename*`, `notice_*` and `*_config` functions rewrite a product's source.
Its middle 646 lines (`packages/lagrange_kernel/lib/lagrange/product/upgrade.ex:456-1101`) are the kernel's own dated
steps, and they alone name kernel modules (`Lagrange.Accounts.Gettext` at
`:11` and `:984`, `Lagrange.Product` at `:1020`, `Lagrange.Platform.Config`
at `:1062`).

Three packages' upgraders call the step interface and nothing else of it:
`lagrange_web_kit.upgrade` (`run`, `notice_calls`, `notice_modules`),
`lagrange_storage.upgrade` and `lagrange_billing.upgrade` (`run`,
`move_config`). The approved `point-every-package-edge-downward` moves the
whole of `Lagrange.Product.Upgrade.*` into a new dev-only package above the
kernel (its design D1). Those three upgraders sit below that package (web
kit in `framework`, storage and billing in `platform`, `ops/layers.exs`),
and `mix lagrange.upgrade` finds each upgrader by its path in its own
package (`packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:435`,
`:758`). Moving the module as one piece would turn three downward calls
into upward ones, which that change's own edge rule (`platform/FR-155`)
refuses. Its proposal, design and tasks name none of the three.

The upgrader has also grown since that change measured it:
`upgrade.ex` 653 to 1,202 lines, `upgrade/layout.ex` 678 to 744, the
`upgrade/` tree 3,605 to 4,362 lines with `upgrade.ex`.

## What Changes

- `Lagrange.Product.Upgrade` keeps only the step interface, stated as the
  module package upgraders call: `run/5`, `rename/2`, `rename_call/4`,
  `retarget_module/3`, `rename_struct_field/4`, `notice_calls/3`,
  `notice_modules/3`, `notice_callbacks/3`, `move_config/3` and
  `remove_config/2`, with their private helpers. It is tagged
  `@moduledoc tier: :extension` and names no kernel module.
- The kernel's dated steps move, verbatim, into
  `Lagrange.Product.Upgrade.Kernel` (`@moduledoc tier: :internal`), which
  only `lagrange_kernel.upgrade` calls.
- Characterization tests are written first for `move_config/3` through the
  storage and billing upgraders, which no test runs today.
- `point-every-package-edge-downward` can then move `Upgrade.Kernel` and the
  `upgrade/` codemods with the kernel task, and place the step interface
  below the three package upgraders (design, Handed on).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. No requirement changes; `skip_specs: true`.

## Impact

- `packages/lagrange_kernel/lib/lagrange/product/upgrade.ex`, a new
  `upgrade/kernel.ex`, and the calls in
  `packages/lagrange_kernel/lib/mix/tasks/lagrange_kernel.upgrade.ex` and
  `upgrade/connection.ex` (the two callers of the moved steps).
- Two new tests in `packages/lagrange_storage/test/mix/tasks/` and
  `packages/lagrange_billing/test/mix/tasks/`.
- `packages/lagrange_kernel/api.snapshot`: the moved functions change
  module.
- Products: none. Every `<package>.upgrade` task keeps its name, path,
  steps and output.

## Relation to other changes

Extends `point-every-package-edge-downward` (approved, 0 of 8 tasks); it
must land before that change's task 3.2. It touches no file of
`upgrade-a-product-that-does-not-compile-yet` (approved, which edits
`lagrange.upgrade.ex`). `expire-compat-packages-in-one-change` (in
progress) already added its step (`replace_removed_packages/1`,
`packages/lagrange_kernel/lib/lagrange/product/upgrade.ex:684`); its remaining tasks 2.1 and 3.3 do not edit
`upgrade.ex`.
