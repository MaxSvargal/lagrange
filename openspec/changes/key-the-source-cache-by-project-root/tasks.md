## 1. Source cache

- [x] 1.1 Write `verification/FR-1181/S1` in `packages/gatehouse/test/gatehouse/source_cache_test.exs`, red on the current file name; then name the scan file by `hash({scan, root})` by design D1. Verify S1. Fault-injection: name the file by `hash(scan)` again; S1 fails because the cloned row is returned as `:stale`. Caught-by: S1.

## 2. Gates

- [x] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate key-the-source-cache-by-project-root --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
