## Why

`LagrangeApp.Naming` (`packages/lagrange_app/lib/lagrange_app/naming.ex`,
public) says it holds "Every name an application derives, derived once, for
the platform and the generators alike" (`packages/lagrange_app/lib/lagrange_app/naming.ex:3-4`), and
`names/1` (`packages/lagrange_app/lib/lagrange_app/naming.ex:99-107`) returns the web, domain and repo modules of
an app. Yet the generator and the probe spell the same names by hand 16
times in 10 files (MEASURED 2026-11-24, `git grep` for `Macro.camelize(app`
and `<> "Web"`, outside `record_pages.ex`):

- `packages/lagrange_gen/lib/lagrange_gen/accounts.ex:398`, `:429-430`, `:494`
- `packages/lagrange_gen/lib/lagrange_gen/accounts/members.ex:47`
- `packages/lagrange_gen/lib/lagrange_gen/base.ex:89`, `:95`
- `packages/lagrange_gen/lib/lagrange_gen/entitlements.ex:40`, `:55`, `:73`
- `packages/lagrange_gen/lib/lagrange_gen/resources.ex:30`
- `packages/lagrange_gen/lib/lagrange_gen/resources/scoped.ex:129`, `:167`
- `packages/lagrange_gen/lib/lagrange_gen/traits.ex:367`
- `packages/lagrange_gen/lib/mix/tasks/lagrange_gen.new.ex:45`
- `packages/lagrange_app/lib/lagrange_app/probe.ex:79`

Each copy is a place where a rule about an application's module names (its
web module, its `Accounts` context) can drift from the one the platform reads.
`LagrangeApp.Naming` has no test of its own.

## What Changes

- `LagrangeApp.Naming.names/1` also returns `prefix` (the module prefix as
  source, `"MyApp"`) and `accounts` (`MyApp.Accounts`). Its three existing
  keys keep their values. No function is added or removed.
- The 16 hand-spelled names read `names/1` instead, so each generated file
  keeps its bytes.
- A characterization test of `names/1`, `domain/1` and `module/2` is
  written first.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. No requirement changes; `skip_specs: true`.

## Impact

- `packages/lagrange_app/lib/lagrange_app/naming.ex` (two map keys) and
  `packages/lagrange_app/api.snapshot` (unchanged: the snapshot lists
  functions, not map keys).
- The 10 files above.
- Generated applications and products: none; every generated file is
  byte-identical, which the generator's golden tests hold.

## Relation to other changes

`move-the-pages-out-of-the-platform` (draft) deletes
`lagrange_gen/record_pages.ex`, so its two copies (`:906`, `:913`) are left
alone. Five approved changes edit some of the same files
(`keep-members-pages-behind-sign-in`,
`keep-the-generator-off-templates-it-did-not-write`,
`give-the-owner-every-record-it-manages`,
`generate-scoped-resources-with-tenant-isolation`,
`generate-a-product-that-boots-from-its-declaration`); each edit here is
one or two lines, so a rebase over any of them is mechanical.
