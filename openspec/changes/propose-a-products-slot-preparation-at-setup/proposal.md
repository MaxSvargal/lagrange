## Why

An Axonn loop run on the loop host 217.194.148.240 (2026-11-20, loops
4b12452c and d0e2bd6f) stalled at the archive: its slot was prepared cold
(`deps.get`, `compile`, `gatehouse.githooks`,
`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:13`), its assets were never built,
and the archive commit's pre-commit hook failed `assets.stale`.
`carry-a-finished-change-to-its-archive` added `loop: [prepare:]`
(`coding-loop/FR-645`) so a product can list the extra commands, but a
person still has to know that the product needs them and write them.
`mix lagrange.loop setup`, the one command run when a product joins a
loop host, says nothing about it
(`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1490`).

## What Changes

- **Setup proposes the slot preparation (`coding-loop/FR-654`).** `mix
  lagrange.loop setup` reads the product's signs: a project (the root, or
  an umbrella app under `apps/`) with an `assets/` directory and an
  `assets.build` alias in its `mix.exs`. When the product's
  `.gatehouse.exs` sets no `loop: [prepare:]`, setup prints the
  `prepare:` those signs call for: `["assets.build"]` for the root,
  `["cmd", "--app", APP, "mix", "assets.build"]` for an umbrella app. With
  no signs it prints nothing about it; a `prepare:` the person wrote is
  left as written and not commented on.

## Impact

- `packages/lagrange_loop`: a new `Lagrange.Loop.PrepareSigns` and the
  `setup` branch of `mix lagrange.loop`.
- Axonn takes the printed line into its own `.gatehouse.exs` in its own
  change.

## Non-Goals

- Writing `.gatehouse.exs`: setup runs in the loop host's clone of the
  product, whose `.gatehouse.exs` comes from the product's main; an edit
  there is an uncommitted divergence the next pull meets. The product
  commits the line.
- Other signs (`npm ci`, `priv/static` digests): the observed stall was
  `assets.build` alone.
- Preparing a slot at setup: `add-a-product-to-a-loop-host`
  (`deployment/FR-452`).
