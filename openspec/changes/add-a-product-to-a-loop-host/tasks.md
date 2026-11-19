## 1. One command per product

- [ ] 1.1 `mix host.add_product <repo>` writes the repo row to the host inventory, converges, runs `mix lagrange.loop setup` in the clone as the loop account and prints the product's probe rows (`deployment/FR-441`).

## 2. Probe rows name their fix

- [ ] 2.1 Every probe `fail` row carries a fix line; `--fix` runs those that are a converge and prints the rest (`deployment/FR-442`).

## 3. A warm slot at setup

- [ ] 3.1 `mix lagrange.loop setup` prepares one worktree slot with deps fetched and compiled, and a run takes it before it prepares a new one (`deployment/FR-443`).
