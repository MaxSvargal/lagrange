## Why

`package_surface` is the one heavy gate step that is CPU-bound in our own
code, so it is the one place a Rust rewrite was worth pricing. It does
not pay: the work is per file and repeats on unchanged files, which a
content-keyed cache removes without a second language.

- One whole-tree run in a warm VM takes 14.8 s wall and 20.2 s of VM
  CPU across schedulers; a second run in the same VM takes 15.8 s, so
  nothing is reused (MEASURED 2026-11-05, load 17 to 26).
- Of the traced time, 12.8% is `Code.string_to_quoted/2` and most of the
  rest is `Macro.prewalk/3` and `Macro.traverse/4`: each package's task
  walks each of its files' AST about eight times, one walk per check
  (`package_surface.ex` lines 306 to 688), and `by_file/1` parses every
  consumer file again. `parse/1` keeps the AST in the calling process's
  dictionary, so the `Task.async_stream/3` workers share nothing.
- Over 2026-10-28 to 11-05 the catch ledger holds 1,310 precommit runs
  of the step (median 11.6 s, p90 47 s, 7.7 h in all) and 150 prepush
  runs (median 12.2 s).

## What Changes

- Each per-file fact `package_surface` derives (calls, names, exports,
  options, env reads, docs) is computed in one walk and kept in
  `Gatehouse.SourceCache` under the file's content hash, as
  `Gatehouse.SourceRules` and `Gatehouse.Graph.References` already do.
- The cross-file part (which package names which export) runs over the
  cached facts.

## Non-Goals

- A Rust CLI or NIF. Considered and rejected in the design: it would
  parse Elixir with tree-sitter-elixir, whose tree is not
  `Code.string_to_quoted/2`'s, and add a toolchain on the dev machine and
  the staging host for a step the cache brings under 3 s.
- Changing what the step reports.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1052`.

## Impact

- `gatehouse`: `Gatehouse.PackageSurface` (`parse/1`, `by_file/1`, the
  per-check walks), `Gatehouse.SourceCache` (reused).

## Consumers

- Axonn, Reelsberry, RESHER: no edit; their `package_surface` runs reuse
  the cache. Cost: about one cache file per scan under
  `_build/gatehouse_cache/`.
