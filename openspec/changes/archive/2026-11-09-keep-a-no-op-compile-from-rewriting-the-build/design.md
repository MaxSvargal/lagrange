## Context

Profiling the gates for the Rust question
(`scan-the-repository-once-per-gate-run` holds the whole table) found
that the fixed cost of a root `mix` command is larger than a no-op
compile needs. `MIX_DEBUG=1 mix compile` on a no-op tree: root
`deps.loadpaths` 2.9 to 4.2 s (each path package's compile chain, 23
of them), root `compile.elixir` 3.0 to 5.1 s, all of it protocol
consolidation, at load 15 to 24.

| Run, `MIX_ENV=test`, MEASURED 2026-11-05 | Wall | User + sys CPU | Max RSS | Load |
|---|---|---|---|---|
| `elixir -e ':ok'` | 0.20 s | 0.42 s | 86 MB | 10.7 |
| `mix help compile` | 0.77 s | 1.6 s | 122 MB | 15.9 |
| `mix run --no-start --no-compile -e ':ok'` | 0.86 s | 1.5 s | 140 MB | 11.3 |
| `mix compile`, no-op | 4.74 s | 6.9 s | 437 MB | 13.7 |
| `mix compile`, no-op, paired run | 4.59 s | 7.33 s | n/a | 21 |
| `mix compile --no-protocol-consolidation`, no-op, paired run | 3.01 s | 4.85 s | n/a | 21 |
| `mix run -e ':ok'` (starts the apps) | 5.70 s | 8.0 s | 476 MB | 11.0 |

## Decisions

### D1. Find the write first

Task 1.1 removes one suspect at a time on a scratch copy of the build
and runs the scenario: the Boundary compiler (its three manifests per
package), then `elixir_make` (`muontrap` prints `==> muontrap` on every
command). The fix follows from the one whose removal makes the
scenario pass; an upstream fix is pinned in `mix.lock`, never patched
in `deps/`.

### D2. Keep the Boundary checks

Dropping the `:boundary` compiler would pass the scenario and lose
`boundary.packages`; it is not an option.

### D3. Keep the root's consolidated protocols across `deps.loadpaths`

Removing suspects by D1 found the write in Mix 1.20.4 itself, not in a
dependency. A path dependency compiles with `consolidate_protocols:
false` but inherits the root's consolidation path, and its protocol
compiler deletes that directory when consolidation is off. The root's
`compile.elixir` then finds no consolidated protocols and rebuilds all
44. Elixir's `main` fixes this; `mise.toml` pins 1.20.4.

The fix is a `deps.loadpaths` alias in the root `mix.exs`: it moves
the consolidated directory aside for the run, puts it back if nothing
rebuilt it, and removes the copy. The aside name carries the OS pid,
so two commands in one tree never share it. Boundary is pinned at
0.12.0 in `mix.lock`, which skips its references manifest when
nothing recompiled.

0.12.0 still rewrites `compile.boundary_view_v2` with the same bytes
on every compile. SCR-001 asks to allow that one file; S1 asserts the
bytes are unchanged.

Products get the alias only by copying it; `Gatehouse.StepAlias` is
left alone, since the Mix fix makes the alias obsolete on the next
Elixir release.

## Measurements

`MIX_ENV=test mix compile`, no-op tree, three runs each, MEASURED
2026-11-05. The 1-minute load stayed above 10 throughout (other lanes
were compiling), so these are upper bounds.

| Run | Wall | User + sys CPU | Load |
|---|---|---|---|
| Before 1 | 18.11 s | 10.34 s | 30.7 |
| Before 2 | 9.26 s | 10.45 s | 28.7 |
| Before 3 | 8.50 s | 10.14 s | 27.3 |
| **Before, median** | **9.26 s** | **10.34 s** | |
| After 1 | 1.85 s | 3.93 s | 18.8 |
| After 2 | 1.71 s | 3.68 s | 17.9 |
| After 3 | 1.67 s | 3.23 s | 17.9 |
| **After, median** | **1.71 s** | **3.68 s** | |

Max RSS fell from 396 to 518 MB to about 200 MB. Both medians meet
the target (3.0 s wall, 5.0 s CPU).

## Reuse record

- Mix's own `--verbose` output and file modification times are the
  oracle; no new tool.

## Enforcement

`testing/FR-1053/S1` in `ops`' suite, tagged as slow (it compiles the
workspace twice).

## Risks / Trade-offs

- **Upstream.** If the cause is in a dependency, the fix waits on its
  release; the scenario stays red as the record until then.

## Open Questions

- Whether the 23 path packages' own compile chains (about 0.1 s each
  on a no-op) can be skipped by Mix when nothing changed; out of scope.
