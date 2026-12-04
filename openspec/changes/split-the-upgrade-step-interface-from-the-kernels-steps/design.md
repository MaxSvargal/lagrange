## Context

See proposal.md, Why. Each package that renames something a product names
ships `mix <package>.upgrade <from> <to>`, and `mix lagrange.upgrade` runs
every one it finds at `packages/<package>/lib/mix/tasks/<package>.upgrade.ex`
in the new ref. Each upgrader is an Igniter task wrapped in
`if Code.ensure_loaded?(Igniter.Mix.Task)` and hands its dated steps to
`Lagrange.Product.Upgrade.run/5`.

## Evidence (MEASURED 2026-11-24, origin/main 526adf831)

- `upgrade.ex` is 1,202 lines with 24 `def`. Callers of each public
  function outside its own file (`git grep -l "Upgrade.<name>("`, lib only):

  | Function | Callers |
  |---|---|
  | `run/5` | kernel, web kit, storage and billing upgraders |
  | `move_config/3` | storage and billing upgraders |
  | `notice_calls/3`, `notice_modules/3` | kernel and web kit upgraders |
  | `rename/2` | kernel upgrader, `upgrade/connection.ex` |
  | `products/1` | `upgrade/connection.ex` |
  | 16 others | the kernel upgrader only, or no caller (`lagrange_variables/0`, `runtime_packages/0` are read inside the file) |

- Kernel names appear only in the dated-steps half: `use Gettext, backend:
  Lagrange.Accounts.Gettext` (`:11`, used by `declare_locales/1`, `:958-1013`),
  `Lagrange.Product` (`:1015-1030`), `Lagrange.Platform.Config` (`:1062`),
  `Mix.Tasks.Lagrange.Host.Playbook` (`:669`).
- The upgrade tree: `upgrade.ex` 1,202, `upgrade/layout.ex` 744,
  `upgrade/connection.ex` 728, `upgrade/config_prune.ex` 633,
  `upgrade/test_helper.ex` 619, `upgrade/defaults.ex` 294,
  `upgrade/root_pin.ex` 142 (4,362 lines), and
  `lib/mix/tasks/lagrange_kernel.upgrade.ex` 494.
  `point-every-package-edge-downward` measured 3,605 on 2026-11-05.
- The package upgraders: `lagrange_web_kit.upgrade.ex` 246 lines,
  `lagrange_storage.upgrade.ex` 47, `lagrange_billing.upgrade.ex` 47,
  `lagrange_gen.upgrade.ex` 332 (which does not call `Lagrange.Product.Upgrade`).
- Tests: the kernel has 11 upgrade test files under
  `packages/lagrange_kernel/test/lagrange/product/` and 3 under
  `test/mix/tasks/`; the web kit has `lagrange_web_kit_upgrade_test.exs` and
  `agent_cursors_upgrade_test.exs`. No test runs the storage or billing
  upgrader, and no test names `move_config`, `remove_config`,
  `notice_calls` or `notice_modules`.
- `run/5` calls `git merge-base --is-ancestor` twice per step
  (`packages/lagrange_kernel/lib/lagrange/product/upgrade.ex:1111-1119`); the kernel upgrader has 24 dated steps, so one
  kernel upgrade starts up to 48 git processes. Kept as it is here (an
  upgrade runs once per pin move).

## Goals / Non-Goals

Goals: one module that is the interface a package upgrader programs
against, with no kernel name in it; the kernel's own steps in a module of
their own. Non-goals: moving any module out of the kernel (that is
`point-every-package-edge-downward`), changing a step, an upgrader's output,
`lagrange.upgrade`'s discovery, or the `git` calls of `run/5`.

## Target interface

```elixir
defmodule Lagrange.Product.Upgrade do
  @moduledoc tier: :extension
  # A dated step: the framework commit that made the change, the rewrite,
  # and optionally the api.snapshot rows it covers (platform/FR-100).
  @type step ::
          {commit :: String.t(), (Igniter.t() -> Igniter.t())}
          | {String.t(), (Igniter.t() -> Igniter.t()), [covers: [String.t()]]}

  @spec run(Igniter.t(), from :: String.t(), to :: String.t(), [step()], Path.t() | nil) :: Igniter.t()
  @spec rename(Igniter.t(), [{module(), module()}]) :: Igniter.t()
  @spec rename_call(Igniter.t(), {module(), atom(), arity()}, {module(), atom()}, term()) :: Igniter.t()
  @spec retarget_module(Igniter.t(), module(), module() | nil) :: Igniter.t()
  @spec rename_struct_field(Igniter.t(), module(), atom(), atom()) :: Igniter.t()
  @spec notice_calls(Igniter.t(), {module(), atom(), arity()}, String.t()) :: Igniter.t()
  @spec notice_modules(Igniter.t(), [module()], String.t()) :: Igniter.t()
  @spec notice_callbacks(Igniter.t(), {module(), atom(), arity()}, String.t()) :: Igniter.t()
  @spec move_config(Igniter.t(), [module()], atom()) :: Igniter.t()
  @spec remove_config(Igniter.t(), term()) :: Igniter.t()
end

defmodule Lagrange.Product.Upgrade.Kernel do
  @moduledoc tier: :internal
  # rename_old_names/1, drop_framework_pins/1, notice_pin_shadows/1,
  # gate_host_playbook/1, gate_restated_deps/1, replace_removed_packages/1,
  # runtime_deps_env/1, gate_encapsulated/1, fetch_locked/1,
  # leave_out_defaults/1, declare_locales/1, products/1, and the private
  # helpers only they use; unchanged arities.
end
```

The type and spec arities are those on `main`; task 2.3 copies them from
the code, not from this table, where they differ.

## Decisions

### D1. Split by caller, not by topic

The line is "called by another package's upgrader" plus the helpers those
functions need. `rename/2`, `rename_call/4`, `retarget_module/3`,
`rename_struct_field/4` and `notice_callbacks/3` have only the kernel as a
caller today but name no kernel module and are what the next package
upgrader will need, so they stay in the interface. Alternative: keep only
the four functions other packages call (rejected: the next package upgrader
would have to reach into `Upgrade.Kernel` or copy a rename).

### D2. Same module name for the interface

The interface keeps the name `Lagrange.Product.Upgrade`, so the three
package upgraders and `packages/lagrange_gen/usage-rules.md` stay as they
are. The dated steps take the new name, because only the kernel calls them.

### D3. Tier `:extension`

The interface is what a package (or, later, a product's own upgrader)
implements against, which is the `:extension` tier. Its `run/5` takes the
list of `step()` values, written as a type here for the first time.

## Handed on to point-every-package-edge-downward

That change's D1 then moves `Upgrade.Kernel`, `upgrade/*.ex` and the kernel
task to `lagrange_devtools`. The interface must sit in a package below the
web kit, storage and billing that the products load in `:dev`, and name no
kernel module, which this split makes true. Recommendation: `gatehouse`
(layer `library`, already loaded in a product's dev and test, already
declaring Igniter, optional, for `gatehouse.install`,
`packages/gatehouse/mix.exs:47`), with the three packages
listing it `only: [:dev, :test]`. Alternatives for that change: keep it in
the kernel (keeps the kernel's Igniter edge its metric wants gone); a
`reaches` row per package upgrader (grows the rows its metric lowers).

## Reuse record

- `Igniter.Upgrades` (`igniter.upgrade`): runs a package's upgrade steps by
  version; not adopted, the framework keys steps to commits, not versions
  (`platform/FR-075`), and `lagrange.upgrade` already skips an upgrader
  that uses it (`packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:765`).
- `split-the-runner-by-responsibility`: move-then-delegate with an unchanged
  test diff as the oracle; adopted.
- `Lagrange.Product.Upgrade.Connection` and the other `upgrade/*.ex`
  modules: the existing pattern of one module per dated codemod; the new
  `Upgrade.Kernel` follows it.

## Risks / Trade-offs

- [An untested function moves] task 1 tests `move_config/3` and
  `remove_config/2` first; `notice_*` are covered by the web kit's upgrader
  tests.
- [`expire-compat-packages-in-one-change` or another lane adds a kernel
  step meanwhile] the step goes to `Upgrade.Kernel` on rebase; the
  interface module stays free of kernel names, which task 2.3 checks.
- [The api snapshot moves] the kernel's `api.snapshot` changes module for
  the moved functions; no product calls them (`state-the-public-surface`
  `sort.tsv` lists no `Lagrange.Product.Upgrade` row).

## Migration Plan

One lane. Rollback is a revert; no product-facing name moves.
