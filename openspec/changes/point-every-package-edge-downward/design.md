## Context

ADR 0008 and `ops/layers.exs` order the packages; the `layers` gate
checks source references only. `remove-confusing-names` renames the
deploy package and adds a generic rename step to the upgrader. This
change moves the upgrader once, after that step exists.

Two other drafts edit the upgrader this change moves, so it lands after
them and moves their work with the rest instead of rebuilding it in
`lagrange_devtools`: `version-the-public-surface` (its tasks 2.1, the
`covers:` field on each upgrade step, and 2.2, `mix lagrange.upgrade
--dry-run`) and `tell-a-caller-when-its-signal-missed-the-run` (its
notices in `Upgrade.rename_call/3`, tasks 2.1 to 2.4).

## Decisions

### D1. One dev-only package for product tooling

`lagrange_devtools` holds `Lagrange.Product.Upgrade.*` (renamed
`LagrangeDevtools.Upgrade.*` with the package rule of
`remove-confusing-names`), the `lagrange_kernel.upgrade` and
`lagrange.host.playbook` tasks. It depends on the kernel, the deploy
package and Igniter. Alternatives: move the upgrader into `lagrange_gen`
(rejected: gen is a tenant-runtime package a product may list for
runtime, and it would gain the kernel); keep it in the kernel behind
`Code.ensure_loaded?(Igniter)` (rejected: the source still names upper
packages, so the reaches stay).

### D2. Installers compose by task name

`Igniter.compose_task("lagrange_gen.gen.payments", argv)` names a task by
string; Mix resolves it at run time in the product, so the package has no
compile edge to gen. The generation code moves to gen unchanged.

### D3. Layers read `mix.exs`

`Gatehouse.Graph` already reads `deps/0` for the package graph; the
layers check adds the rule over those edges, skipping `only: :test`.

Open with `declare-the-public-surface-in-one-place` D4, which folds
`layers` into one `surface` step; the lane amending that draft keeps
`layers` as a step of its own. The `mix.exs` edge rule is one rule of
whatever runs the layer check when this change lands: today the
`layers` step, and inside `surface` if D4 folds it. Neither change adds
a second step for it. Which of the two shapes holds is settled in
declare's D4, and this change's task 1.2 follows it.

### D4. The engine's layer follows its graph

`lagrange_engine` moves to `platform`. Its runtime edge is resource
only; packages that depend on it stay in `framework`.

### D5. The last kernel upgrade adds the package

Before deletion, the kernel's upgrader gains one step that adds
`{:lagrange_devtools, ..., only: :dev}` to the product, so the next
upgrade runs from the new package.

## Reuse record

- `Igniter.compose_task/3` for D2.
- `Gatehouse.Graph` package edges for D3.
- `Lagrange.Product.Upgrade.rename_package` from `remove-confusing-names`
  for the module rename in D1.
- The upgrader as `version-the-public-surface` (`covers:`, `--dry-run`)
  and `tell-a-caller-when-its-signal-missed-the-run` (`rename_call/3`
  notices) leave it, moved as is.
- Rejected: Mix's `xref graph --label compile-connected` as the edge
  rule (it ignores optional edges).

## Enforcement

- `platform/FR-154` is a release test over a fixture product.
- `platform/FR-155` is the `layers` gate; `ops/layers.exs` loses the three
  upgrader `reaches` rows, and a stale row already fails `platform/FR-067`.

## Risks / Trade-offs

- [A product upgrades across the move] D5 adds the package in the last
  kernel-hosted step, so an upgrade from any older pin still finds the
  upgrader.
- [CI builds products in prod] `only: :dev` keeps the tools out; the
  upgrade runs only on a developer machine.

## Migration Plan

Engine layer and the edge rule (with the three edges listed as failures),
then the installers, then the dev package with the kernel's last step,
then delete the kernel's copy.

## Open Questions

None.
