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

The walk's steps take `(node, acc)`. `collect/2` rewrites a piped call
before the walk descends into it, so the walk also hands the call as
written to the other steps. `parse/1`, `attributes/1` and `aliases/1`
stay public for `Gatehouse.API`, `KitSurface` and `NewExports`.

### D1a. One read of a package's facts per run, and globbing in parallel

With D1 alone a warm run still took 4.59 s of VM CPU (Measurements).
Every lib-side check read each file's facts again, seven or eight
times in each of the four `measure/2` calls per package, and each read
copies the whole term, calls included, out of ETS. The checks now read
one list per package and run, the facts less `calls` and `names`, held
by `SourceCache.once/2`. The consumer roots, three `git` processes
each, were listed one after another; they are listed in parallel within
the run's memo.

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

- `Gatehouse.SourceCache.fetch/4`, `memoized/1`, `memoized/2` and
  `once/2`: reused.
- `Gatehouse.PackageSurface.parse/1`: the checks read the cached facts
  instead; it stays for its three other callers.

## Enforcement

`testing/FR-1052/S1` and `S2` in `gatehouse`'s suite, counting parses
as `Code.string_to_quoted/2` calls under a call trace.

## Risks / Trade-offs

- **Cache size.** One more scan under `_build/gatehouse_cache/`, about
  the size of the `Gatehouse.Graph.References` one (0.5 to 0.8 MB).

## Open Questions

None.

## Measurements

`Gatehouse.PackageSurface.main([], root)` twice in each of three `mix
run --no-start` VMs on this repository, as in Context; wall and VM CPU
(`:erlang.statistics(:runtime)`) per run, on 14 cores. The second run
in a VM is the warm one; the first already finds the disk cache warm.
The oracle for each edit compared the old module and the new on one
tree (task 2.1).

| Code | MEASURED | 1-minute load | Run 1 wall / CPU, median | Run 2 wall / CPU, median |
|---|---|---|---|---|
| before | 2026-11-05 | 12 to 17 | 9.77 s / 18.07 s | 12.77 s / 17.64 s |
| D1 | 2026-11-05 | 8.8 to 10.7 | 5.90 s / 5.29 s | 4.80 s / 4.59 s |
| D1 and D1a | 2026-11-05 | 17.5 to 20.4 | 4.96 s / 4.50 s | 2.92 s / 3.57 s |
| D1 and D1a | 2026-11-06 | 49 to 58 | 14.23 s / 5.73 s | 11.28 s / 5.20 s |

Runs, wall / CPU: before 16.30 / 20.62 then 13.45 / 18.58, 8.99 /
17.70 then 8.95 / 17.07, 9.77 / 18.07 then 12.77 / 17.64. D1: 6.09 /
7.05 then 4.80 / 4.59, 4.55 / 4.82 then 4.42 / 4.57, 5.90 / 5.29 then
5.50 / 4.60. D1 and D1a: 4.96 / 5.54 then 2.92 / 3.54, 3.12 / 3.91 then
2.66 / 3.57, 5.09 / 4.50 then 3.60 / 3.58.

The target, 3 s wall and 4 s CPU at a load under 10, is met by the
warm run at a load of 17.5 to 20.4; the machine did not fall under 10
while other lanes ran. The step as task 1.1 ran it,
`mix gatehouse.step package_surface --format json`, took 23.15, 16.28
and 16.42 s before at a load of 11 to 15 and 45.45, 71.80 and 57.03 s
after at a load of 59 to 72 (MEASURED 2026-11-06), RSS 205 to 218 MB
both; at five times the load those runs say nothing about the change.
Its findings, `[]`, are the same.
