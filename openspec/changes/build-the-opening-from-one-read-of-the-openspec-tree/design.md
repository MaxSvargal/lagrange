## Context

`Roadmap.build/3` derives the settings and the tree from `root`, then the archive index and the graph. The opening needs the same tree for its own rows and then asks the roadmap, which loads it again.

## Decisions

- **D1. An option, not a new arity.** `build(root, settings, tree: tree)` keeps the three-argument shape, so the five other callers compile unchanged.
- **D2. The caller owns freshness.** A passed tree is used as given; the opening loads it at its start, as it reads the rest of its inputs.

## Evidence

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/roadmap.ex:35-38`: `build/3` calls `Tree.load(root, settings)` unconditionally.
- `packages/lagrange_loop/lib/lagrange/loop/opening.ex:104`, `:141`, `:195` (`origin/lane/wavefix-1126` at `ce9bd8d35`): two `Tree.load(root, settings).changes` comprehensions and one `Roadmap.build(root, settings)`.
- `packages/lagrange_loop/test/lagrange/loop/opening_test.exs:156` (`coding-loop/FR-693/S3`, same lane): timed out at 78 s under load on a seat, and at 60000 ms in `aff1` (`1795754277163473-f2fc`) of lane wavefin-1127 (`~/lanes/wavefin-1127.md`, "Reds left"; it did not recur in aff2 or aff3).

## Risks / Trade-offs

- [A tree passed in goes stale] -> the opening is one short call; the caller loads it at the start.
