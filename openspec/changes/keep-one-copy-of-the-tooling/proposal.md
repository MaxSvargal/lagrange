> Superseded 2026-11-18 by `install-git-hooks-from-gatehouse-only`: the part that keeps hooks in one place moves there; the rest stands. Ticked work stands; the change now depends on `install-git-hooks-from-gatehouse-only`.

## Why

Axonn and Lagrange hold 43 of the same paths under `ops`, 14 of them under `lib`, and many have diverged in only a few lines. Six data files are byte-identical. Axonn also keeps more than 7,600 lines of generic tasks in `dev/mix_tasks` and `ops/lib` that another product would want. A fix lands in one copy and the other goes stale. Reelsberry's `ops` is 19 data paths, which shows the target.

Depends on: `stop-the-gates-reporting-green` for `gatehouse.githooks --check`.

## What Changes

- **Generic tasks move to the Gatehouse packages.** The `openspec.*` family and `verify.change` go to `gatehouse_openspec`. `mutants.check` does not move: `run-mutation-testing-on-demand-and-weekly` takes mutation out of every gate, and a product deletes its copy and runs `mix gatehouse.mutate` instead (amended 2026-11-14). The `lint.*`, `docs.*`, `migrations.check` tasks and `merge_check`, `main_failures`, `migration_layers`, `platform_mechanics` go to `gatehouse`.
- **A product's `ops` holds data and product rules.** The 14 shared `lib` files split into generic code in Gatehouse and data read from the product. A gate reports Elixir in a product's `ops` that matches a framework file.
- **Hooks come from one place.** `.githooks` copies and Axonn's hand-rolled hook and merge-driver install give way to `mix gatehouse.githooks`.
- **A product's deploy extends the package's.** `host.deploy` takes hooks for Axonn's checkout and role converge, rather than a fork of the package's script. The gateway step is `encapsulate-the-sandbox-libraries`' `mix host.gateway`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: where gate code lives.
- `deployment`: how a product extends the deploy script.

## Impact

- `gatehouse`, `gatehouse_openspec`: new tasks, moved rules.
- `lagrange_host`: `priv` deploy script and `host.deploy`.
- Lagrange `ops/lib`, `dev/mix_tasks`, Axonn's `ops`, `dev/mix_tasks`, `.githooks`, `mix.exs` and `ops/host/deploy.sh`.

## Non-Goals

- Moving `gatehouse/runs` or `lanes` data that truly is Axonn's. Those files become data.
- Moving `graders.sh` or `probe.sh`, which are Axonn-specific.
- Merging the two `.gatehouse.exs` files. Their rule lists differ on purpose.
- Moving the product-level platform candidates, which are `port-the-products-to-the-standard-connection`.

## Consumers

- Axonn.
  Cost: more than 7,600 lines leave its tree, its aliases change, and its deploy script shrinks to hooks.
  Escape hatch: a product can keep a rule in its `ops` with a recorded reason.
- Reelsberry.
  Cost: nothing changes, and it gains the moved tasks through its pin.
  Escape hatch: not needed.
