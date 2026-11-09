## Why

The owner asked whether any heavy gate task would pay to be rewritten in
Rust. The profile in this change's design says no: the heavy scanner
steps wait on `git` child processes, not on Elixir CPU.

- One whole-tree `source_rules` run starts 146 `git` processes, which
  take 15.1 s of its 23.9 s wall. `registries` starts 309 (7.1 s of
  16.7 s), `package_surface` 153 (2.6 s) and `dead_paths` 45 (1.0 s).
  Each glob's base directory gets its own `git ls-files`, `git rev-parse
  --is-inside-work-tree` and `git check-ignore`, and the diff rules run
  `git diff` once per package. The VM's own CPU in `source_rules` is
  5.8 s and in `registries` 0.96 s (MEASURED 2026-11-05, load 17 to 30).
- Over 2026-10-28 to 11-05 the catch ledger holds 1,308 `source_rules`
  runs (median 13.4 s, 9.9 h in all), 1,183 `registries` runs (median
  6.1 s, 3.0 h) and 783 `dead_paths` runs (median 3.1 s, 1.0 h).
- The `text` step reads every listed file, checks the whole file with
  `String.valid_utf8?/1`, splits it into lines and runs the Cyrillic
  regex on each line. One run is 2.9 s wall and 1.08 s of VM CPU, 62% of
  it in `String.valid_utf8?/1` and 30% in the regex, most of it on files
  that hold no Cyrillic byte at all.

## What Changes

- A gate run lists the repository with one `git ls-files` and reads one
  diff, shared by every step the run starts in its VM; a step's base
  directory is a prefix filter on that listing.
- The `text` step looks for the UTF-8 lead bytes of the Cyrillic blocks
  with `:binary.match/2` before it splits a file into lines, so a file
  without one costs one scan.

## Non-Goals

- Rust, a NIF or ripgrep. The work left after this change is under one
  second of CPU per step; a second toolchain would cost more than it
  saves.
- Changing what any step finds. The findings stay byte for byte.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1055` and `testing/FR-1056`.

## Impact

- `gatehouse`: `Gatehouse.SourceRules` (`list_files/1`, `listed/3`),
  `Gatehouse.SourceRules.TestHygiene`, `Gatehouse.SourceRules.NewExports`,
  `Gatehouse.Text`, `Gatehouse.Gates` (one memo per run).
- `lagrange_ops`: none in code; the step timings in `docs/agents/gates.md`
  stay as generated.

## Consumers

- Lagrange: `packages/gatehouse/lib/gatehouse/source_rules.ex` lists the
  files once per gate run.
- Axonn, Reelsberry, RESHER: no edit. Their gate runs start fewer `git`
  processes.

Cost: none for a consumer.
Escape hatch: none needed; each check reports what it reported before.
