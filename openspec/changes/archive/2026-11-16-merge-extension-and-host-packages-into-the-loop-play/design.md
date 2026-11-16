## Context

`LagrangeHost.Playbook` derives the loop play from the registered manifests (`deployment/FR-095`, `deployment/FR-247`). Its `@loop_vars` set `lagrange_base_extra_packages` as a play var, and playbook vars outrank the inventory's `group_vars/all` (the same reason `let-extensions-extend-the-host` D3 puts overridable defaults in role defaults). An inventory therefore could not add a package, and a product's need had no home but the kernel's list.

## Goals / Non-Goals

**Goals:** a product or extension adds a package through its own manifest; a host adds one through its inventory; neither hides the other.

**Non-Goals:** the host and tenant plays, and other lists.

## Decisions

### D1. The pattern: a list variable is platform default + extension part + host part, merged, never replaced

Three owners, three places, one sum:

| Part | Owner | Where |
|---|---|---|
| platform default | the kernel | role `defaults/main.yml` (`lagrange_base_packages`) |
| extension part | a registered extension, library or the product | its manifest key (`packages:`), merged by the Playbook into the play var `lagrange_base_extra_packages` |
| host part | the host inventory | `group_vars`, `lagrange_base_host_packages` (default `[]`, never set by a play) |

The role installs the concatenation. A part never replaces another: the host part is a separate variable because a play var and an inventory var of the same name would shadow each other. Later lists copy this shape: a manifest key, a play-derived variable, a host variable.

### D2. The manifest key merges like `parts`

`packages:` is read as a literal list by the existing manifest reader. The Playbook concatenates the lists in manifest order, which is already the registration order (kernel, extensions, libraries, product), and drops repeats. A manifest of an unregistered extension contributes nothing, as for its roles.

### D3. The owner of a product's need is the product's extension

`qpdf` and `poppler-utils` are what a product's tests need, so the product names them. A loop host converged from an inventory that registers no such extension still needs them, so its inventory sets the host part until it registers one.

### Alternatives rejected

- *A play var the inventory may override.* It would replace the kernel's list, and a host would lose `tmux` by naming `qpdf`.
- *Moving the kernel's four packages into role defaults and dropping the play var.* The loop play would then run without them on a host whose inventory sets `lagrange_base_extra_packages`; the extension part could not be merged.
- *Another entry in the hard-coded `@loop_vars`.* It puts a product's need in the kernel.

### Reuse record

`LagrangeHost.Playbook`'s manifest order and `vars/2`-style merging; the base role's existing `lagrange_base_extra_packages`; the role-test style of `base_packages_test.exs`.

### Enforcement

`deployment/FR-405/S1` to `S3` by `test/base_packages_test.exs`.

## Risks / Trade-offs

- [A manifest adds a package to every loop host it is registered on] -> intended; the host part exists for a host that registers none.
- [The molecule scenario keeps its own copy of the list] -> `base_packages_test.exs` checks it lists `zip`.
