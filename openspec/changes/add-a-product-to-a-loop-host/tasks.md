## 1. One command per product

- [ ] 1.1 `mix host.add_product <repo>` writes the repo row to the host inventory, converges, runs `mix lagrange.loop setup` in the clone as the loop account and prints the product's probe rows (`deployment/FR-450`).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/host_add_product_test.exs` green, placing `deployment/FR-450/S1`.

## 2. Probe rows name their fix

- [ ] 2.1 Every probe `fail` row carries a fix line; `--fix` runs those that are a converge and prints the rest (`deployment/FR-451`).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/host_probe_fix_test.exs` green, placing `deployment/FR-451/S1`.

## 3. A warm slot at setup

- [ ] 3.1 `mix lagrange.loop setup` prepares one worktree slot with deps fetched and compiled, and a run takes it before it prepares a new one (`deployment/FR-452`).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/warm_slot_test.exs` green, placing `deployment/FR-452/S1`.
