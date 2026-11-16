## Why

A loop host needed two more apt packages, `qpdf` and `poppler-utils`, which a product's print-form tests run. The base role installs `lagrange_base_packages + lagrange_base_extra_packages`, and the loop play sets `lagrange_base_extra_packages` as a play var from a list hard-coded in `LagrangeHost.Playbook` (`packages/lagrange_host/lib/lagrange_host/playbook.ex:722`). A play var outranks an inventory's `group_vars`, so neither the host inventory nor a product extension has a supported way to add a package: the only way was to edit the kernel's list for a need that is the product's.

This change follows `let-extensions-extend-the-host`, which lets an extension declare what it needs from the host (`platform/FR-072` one extension contract, `deployment/FR-095` playbook derived from the registered extensions). Its approved contract names no package list, so the need is a small change of its own that depends on it, not an edit of its approved text.

## What Changes

- A roles manifest may name `packages:`, a list of apt packages (`deployment/FR-405`). The loop play sets `lagrange_base_extra_packages` to the merge of every manifest's list in manifest order (kernel, registered extensions, libraries, product), each package once. The kernel's own four packages move from `playbook.ex` to the kernel's manifest.
- The base role installs `lagrange_base_packages + lagrange_base_extra_packages + lagrange_base_host_packages`. `lagrange_base_host_packages` defaults to `[]`, is never set by a play, and is for an inventory's `group_vars`.
- One pattern, named for later lists: platform default + extension part + host part, merged, never replaced (design D1).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-405`.

## Impact

- `packages/lagrange_host`: `LagrangeHost.Playbook` (reads `packages:`), the kernel's `roles.exs`, the `base` role (`defaults/main.yml`, `tasks/base_packages.yml`), `usage-rules/hosts.md`, `CHANGELOG.md`, `test/base_packages_test.exs`.
- Apps: lagrange_host.

## Non-Goals

- Applying the pattern to the host and tenant plays or to other lists. Each follows when a need shows.
- Moving the molecule scenario's own copy of the list.

## Consumers

- `packages/lagrange_host/priv/ansible/roles/base/tasks/base_packages.yml` installs the sum.
- The loop host inventory (`dev-server-host`) sets `lagrange_base_host_packages: [qpdf, poppler-utils]` until a product extension is registered on that host.
- A product that wants a package on a loop host it is registered on names it in its own `roles.exs` `packages:`.

Cost: one manifest key read by one function and one role variable.
Escape hatch: an inventory sets `lagrange_base_host_packages` without any manifest.
