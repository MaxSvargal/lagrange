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
