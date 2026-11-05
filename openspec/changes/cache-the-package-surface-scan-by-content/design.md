## Context

The owner asked which heavy tasks would pay to be rewritten in Rust.
`scan-the-repository-once-per-gate-run` holds the whole profile; this
change takes the one step that is CPU-bound in Lagrange's own code.

Baseline, `Gatehouse.PackageSurface.main([], root)` in a `mix run
--no-start` VM on this repository at `main`, MEASURED 2026-11-05 with
`:tprof` call time (load 17 to 26 on 14 cores):

| Measure | Value |
|---|---|
| first run wall | 14.8 s |
| second run, same VM, wall | 15.8 s |
| second run, VM CPU | 20.2 s |
| `git` processes per run | 153 (2.6 s) |
| parse share of traced time | 12.8% |
| walk and stdlib share | about 80% (`:lists.mapfoldl_1/3` 12.9 s, `Macro.do_traverse/4` 9.3 s traced) |

## Decisions

### D1. One walk per file, cached by content

The per-check `Macro.prewalk/3` calls become clauses of one walk whose
result is a map of the facts the checks read. It is stored with
`Gatehouse.SourceCache.fetch/4` under `{__MODULE__, :facts}`, so the
module hash invalidates it when the walk changes.

### D2. Rust was priced and rejected

The four conditions for a Rust candidate: CPU-bound in our code (yes);
not fixable by caching, sharing a parse, parallelism or doing less (no:
D1 removes the repeated work, and the step is already parallel); a
self-contained boundary (partly: a CLI would need an Elixir parser);
an oracle (yes: today's findings). The second condition fails. The cost
would also be a Rust toolchain on the dev machine and on the staging
host, a tree-sitter-elixir grammar that does not match
`Code.string_to_quoted/2`, and a second language for agents to
maintain, for at most the 2 to 3 s D1 leaves.

## Reuse record

- `Gatehouse.SourceCache.fetch/4` and `memoized/1`: reused.
- `Gatehouse.PackageSurface.parse/1`: replaced by the cached facts.

## Enforcement

`testing/FR-1052/S1` and `S2` in `gatehouse`'s suite, counting parses
through `Gatehouse.SourceCache`'s miss path.

## Risks / Trade-offs

- **Cache size.** One more scan under `_build/gatehouse_cache/`, about
  the size of the `Gatehouse.Graph.References` one (0.5 to 0.8 MB).

## Open Questions

None.
