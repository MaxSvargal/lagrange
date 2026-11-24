## 1. Count

- [ ] 1.1 Add the source rule `unauthorized_calls` and `ops/baselines/unauthorized_calls.ceiling` at today's counts, and list the file as a keyed ceiling in `.gatehouse.exs`. Verify: `mix test test/source_rules/unauthorized_calls_test.exs` in `ops` grades platform/FR-341/S1 and S2. Oracle: a new `authorize?: false` in a package at its row fails with its line. {tokens: 40000}

## 2. Gates

- [ ] 2.1 Run `mix openspec.check`. Verify it reports nothing about this change. {no-behavior: gate runs}
