## 1. The environment status

- [ ] 1.1 Write `gates/FR-1584/S1` and `S2` first in `packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs` with a stub runner, then record `environment` rows in `gate-worker.sh` (design D1) and let the commit hook pass on them (D2). Verify the file. Fault-injection plan: in `gate-worker.sh`, restore the made-up failed row for an empty failed list; S1's commit on top is refused and its assertion fails. Oracle: a lost heavy run refuses the next commit. {tokens: 35000} {tier: standard}
- [ ] 1.2 Add the one retry (D3) with a test in the same file: a stub that exits 75 once and 0 the second time leaves an `ok` row last. Fault-injection plan: drop the retry; the last row stays `environment` and the test fails. Oracle: an environment stop is never judged again. {tokens: 20000}

- [ ] 1.3 Write `gates/FR-1584/S3` and `S4` first in the same test file, then classify a dependency compile failure with no own failed step as kind `deps` (design D4). Verify the file. Fault-injection plan: in `gate-worker.sh`, drop the `deps` classification; S3's commit on top is refused and its assertion fails. Oracle: a dependency that did not compile refuses the next commit. {tokens: 15000} {tier: standard}

## 2. Gates

- [ ] 2.1 Run `openspec validate record-an-environment-stop-as-no-verdict --strict`, `mix gatehouse.openspec.check` and the lane gate. {no-behavior: gate runs} {tokens: 3000} {tier: standard}
