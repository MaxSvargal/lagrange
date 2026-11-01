## Context

`package_surface` classifies each export from three sources: the packages and `ops` in the
tree, the product clones under `tmp/canary`, and the baseline. The clones are not part of the
tree. `Ops.Canary` writes them from each product's `main` after this step has read them, so a
run reads what the previous run fetched, or nothing at all on a fresh worktree.

## Decisions

### The blocking rows come from the tree alone

`stale/2` and `unhidden/2` classify with the product read removed, which is the view a run
with no clones already has: a `product` row is kept and nothing else moves. `problems/3`
reports the difference between that view and the one with the products, so nothing the clones
show is lost.

Alternatives, each measured against the table in the proposal:

- **Change the `migration_paths/0` row only.** Correct, and it is part of this change, but the
  next product commit that adopts or drops a function fails every Lagrange landing again, and a
  failed clone of one product fails on hundreds of rows.
- **Run the canary before the step.** Every run then reads fresh clones, but a product's push
  still fails Lagrange's, which `testing/FR-295` rules out for a product's failure, and
  `LAGRANGE_CANARY=0` brings back the empty case.
- **Pin `ops/canary.exs`.** The empty case stays, and the canary exists to build each product's
  `main`.

### Reuse record

`Gatehouse.Bookkeeping.stale/3` still decides staleness and `classes/2` still classifies. The
change adds one private function that strips a map, and no new module or setting.

## Risks

A `product` row a product stopped calling stays until a `--write` with the clones present. The
rows are reported on each such run, and `lagrange.maintain` runs that write.
