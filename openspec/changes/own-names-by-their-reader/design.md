## Context

Inventory (report `interfaces-report-v2.md`, section 5): 78 host variables,
~45 test and CI variables, ~12 platform variables read in prod, 2 product
variables named in framework text, ~10 generated-app variables. Host role
defaults hardcode `axonn` (`packages/lagrange_host/priv/ansible/roles/platform/defaults/main.yml`).
Slots live in the product's inventory (axonn `slots.yml`: a 4000/4370, b
4100/4470). `nftables.conf.j2:82` lists one product's dist ports; epmd 4369
is shared. Precedent for a window: `LAGRANGE_PREPUSH` beside `AXONN_PREPUSH`
(engine CHANGELOG Unreleased, `examples/formatter.ex:40`).

## Decisions

- **Internal names are fixed, not configurable.** A configurable span name
  adds surface nobody needs; OTel puts identity in `service.name`.
- **One `lagrange_product` variable, defaulting to `ops/host.exs` `release:`.**
  Every per-product default is a template over it. Alternative: a full
  variable per name. Rejected: 197 knobs for one fact.
- **Prod is not migrated.** `lagrange_product: axonn` reproduces every
  product name, so converge is a no-op for them. Host-wide files renamed to
  `lagrange-*` install beside the old and the converge disables the old
  units.
- **Prod variables mostly leave this change.** After `read-config-not-os-env`
  the platform reads config keys; the product's `runtime.exs` keeps its own
  `AXONN_*` names. What remains to rename is tooling, tests and host scripts.
- **Generated-app names are frozen.** Deployed tenant code reads them with no
  window; renaming breaks live user apps.
- **Span names change in one release.** Dual-emitting spans doubles trace
  volume; a one-time query update is an operator cost, not a user one.
- **Multi-app pieces are a separate change** (`host-several-products-on-one-host`).
- **Host scripts and mix tasks.** Scripts the framework installs take
  `lagrange-*`: `axonn-as` (`roles/toolchain/templates/axonn-as.j2`) becomes
  `lagrange-as`, `axonn-status` (`roles/platform/tasks/status.yml`) becomes
  `lagrange-status`; the converge leaves an `axonn-*` symlink for one pin.
  Paths the mix tasks hardcode derive from `release:` in `ops/host.exs`:
  `host.rollback.ex` names `/opt/axonn/build/ops/host/deploy.sh` and
  `/usr/local/bin/axonn-status`; the deploy log is
  `/var/log/<p>/deploys.log` (`priv/bin/deploy-lock.sh`).
- **The test-role lock is taken under both names for one pin.** A suite on
  the old pin takes `axonn_test_roles`, one on the new pin
  `lagrange_test_roles`; taking both, in that order, keeps two suites on one
  Postgres serialized during the window.

## Reuse record

- `packages/lagrange_host` roles: extended; no new role.
- `ops/host.exs` `release:` key: reused as the product name.
- `LAGRANGE_PREPUSH` window: reused as the pattern.
- `LagrangeTestKit.Database.mix_build/3`: reused as the single setter.

## Enforcement

- Role tests (molecule) grade FR-093/S1-S2.
- A `git grep -E "AXONN_|axonn[-_.]" -- packages` ceiling in `package_surface`
  reports new framework uses outside the generated-app contract list.
- Tests keyed FR-011 and FR-292 in the engine and the test kit.

## Risks / Trade-offs

- [Honeycomb boards, triggers and SLOs query `axonn.*`] → listed and updated
  in the release that renames; unverified which exist.
- [A host-wide unit rename leaves two units running] → the converge disables
  the old unit in the same play; the role test asserts one.
- [`mix host.rollback` switches the release only; it does not reconverge
  roles] → after a rollback the host keeps the `lagrange-*` units and
  scripts, and the old release's tooling calls `axonn-*` names: the one-pin
  symlinks cover it. A rollback past two pins needs a converge at the old
  pin.
- [A converge is re-run] → it finds the new units enabled and the old ones
  absent and changes nothing (FR-093/S3).
- [The window closes while an external CI still sets `AXONN_*`] → the
  window closes only after `git grep AXONN_TEST_` is empty in every repo.

## Migration Plan

1. Lagrange reads both names; setters set both.
2. Host roles derive from `lagrange_product`; host-wide names move.
3. axonn passes `lagrange_product: axonn`; prod converges with no product rename.
4. A later change drops the `AXONN_` fallbacks.

## Open Questions

Resolved by the user, 2026-10-29, taking the recommended option:

- The implementer lists the saved Honeycomb queries, boards and triggers
  that name `axonn.*` through the Honeycomb MCP before the rename lands,
  and updates each one in the same window in which both names are emitted.
  The list goes into tasks.md.

## Follow-up

- Product words in framework code ("studio": `Passkeys.relying_party(:studio)`,
  `accounts.ex:47`; `Operators.studio_account/1`, `accounts/user.ex:588-589`;
  92 mentions in 31 `lagrange_platform/lib` files) belong to the
  product-identity class and are not renamed here.
